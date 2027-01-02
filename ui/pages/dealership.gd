extends "res://ui/pages/stage.gd"
## Browse by class or favourites, compare measured figures and test drive any car.

const Dealer = preload("res://vehicles/dealership.gd")
const FILTERS := ["all", "favourites"]
const CAR_VIEW := Rect2(574, 93, 648, 205)

var filter := "all"
var rival := -1 # compared car, -1 for the one being driven

var strip := preload("res://ui/car_strip.gd").new()


func _init() -> void:
	title = "DEALERSHIP"
	touch_bottom = 514
	hints = [["Q / E", "LB RB", "Class", ""], ["LEFT / RIGHT", "D-PAD", "Car", ""], TURN, MOOD, REV, ["ESC", "B", "Back", "back"]]


func opened() -> void:
	super()
	if rival >= Catalog.size(): rival = -1
	if game.garage_id not in shown(): filter = "all"
	room().refresh()


func shown() -> Array[int]:
	var out: Array[int] = []
	if filter == "all":
		for group: String in Catalog.CLASSES: out.append_array(Catalog.in_class(group))
	elif filter == "favourites":
		var favourites := Dealer.favourites(game.profile)
		for i in Catalog.size():
			if Catalog.DATA[i].id in favourites: out.append(i)
	else: return Catalog.in_class(filter)
	return out


func other() -> int:
	return game.profile.active if rival < 0 else rival


func input(event: InputEvent) -> bool:
	return strip.input(ui, event, room().show_car) or super(event)


func pinch(at: Vector2, factor: float, slide: Vector2) -> void:
	if not strip.AREA.has_point(at): super(at, factor, slide)


func let_go() -> void:
	super()
	strip.cancel()


func closed() -> void:
	let_go()
	strip.ids = []
	strip.offset = 0.0
	strip.shown = 0.0


func build() -> void:
	var id: int = game.garage_id
	var p = game.profile
	var order := shown()
	if id not in order:
		filter = "all"
		order = shown()
	strip.sync(order, id)
	ui.begin_list(146, 514)
	row("filter", "Show", 146, true, 38)
	row("car", "Vehicle", 190, true, 44)
	row("deal", "Your current car" if p.active == id else "Drive this car", 244, false, 40)
	row("test", "Test drive", 290, false, 38)
	row("compare", "Compare with", 334, true, 38)
	row("favourite", "Remove from favourites" if Catalog.DATA[id].id in Dealer.favourites(p) else "Add to favourites", 378, false, 38)
	row("page:customize", "Customize", 426, false, 38, 1)
	row("page:tuning", "Workshop", 426, false, 38, 2)
	row("back", "Back", 470, false, 38)
	ui.end_list()


func value(key: String) -> String:
	match key:
		"filter": return Catalog.CLASSES.get(filter, filter.capitalize())
		"car": return Catalog.DATA[game.garage_id].title
		"compare": return "My car" if rival < 0 else Catalog.DATA[rival].title
	return ""


func activate(key: String, direction: int) -> bool:
	var id: int = game.garage_id
	match key:
		"filter": _filter(direction)
		"car": _browse(direction)
		"deal":
			if id != game.profile.active and game.profile.select_car(id):
				game.toast(game.profile.warning if not game.profile.warning.is_empty() else Catalog.DATA[id].title + " is ready to drive")
		"test": room().begin_test(id)
		"compare":
			rival = posmod(rival + 1 + direction, Catalog.size() + 1) - 1
		"favourite": Dealer.toggle_favourite(game.profile, id)
		_: return link(key)
	return true


func _filter(direction: int) -> void:
	var keys := FILTERS + Catalog.CLASSES.keys()
	if Dealer.favourites(game.profile).is_empty(): keys.erase("favourites")
	filter = keys[posmod(keys.find(filter) + direction, keys.size())]
	var list := shown()
	if game.garage_id not in list: room().show_car(list[0])


func _browse(direction: int) -> void:
	var list := shown()
	if list.is_empty(): return
	room().show_car(list[posmod(list.find(game.garage_id) + direction, list.size())])


func tab(step: int) -> bool:
	_filter(step)
	return true


func draw() -> void:
	strip.draw(ui)
	var id: int = game.garage_id
	var entry: Dictionary = Catalog.DATA[id]
	var spec = Catalog.spec(id)
	var against := other()
	ui._stripe(700, 306, 502, 208, Color("081223ec"), 12)
	ui._text(ui.condensed, entry.title.to_upper(), 722, 340, 32, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 242)
	ui._right(ui.bold, Catalog.CLASSES[Catalog.class_of(id)].to_upper(), 1184, 326, 14, ui.tone("ice"), 205)
	var drive := "FRONT" if spec.front_drive > 0.9 else "REAR" if spec.front_drive < 0.02 else "ALL WHEELS"
	var engine := "ELECTRIC" if spec.electric else "%d CYL" % spec.cylinders
	if spec.gears.size() > 1: drive += "  ·  %d GEARS" % spec.gears.size() # an electric car may have only one
	ui._right(ui.body, "%s  ·  %s" % [engine, drive], 1184, 344, 13, ui.MUTE, 212)
	var mine: Dictionary = room().figures(id, car())
	bars(mine, room().figures(against, game.profile.cars[against]) if against != id else {}, 722, 351, 20.5)
	if against != id:
		ui.draw_rect(Rect2(730, 500, 18, 4), Color("f0a65a"))
		ui._text(ui.body, Catalog.DATA[against].title, 754, 507, 13, ui.MUTE)
