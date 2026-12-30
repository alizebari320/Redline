extends "res://ui/pages/stage.gd"
## Browse every car by class, compare measured figures, try, buy and sell.

const FILTERS := ["all", "owned", "favourites"]
const CAR_VIEW := Rect2(574, 93, 648, 205)

var filter := "all"
var rival := -1 # compared car, -1 for the one being driven

var _said := false
var strip := preload("res://ui/car_strip.gd").new()


func _init() -> void:
	title = "DEALERSHIP"
	touch_bottom = 482
	hints = [["Q / E", "LB RB", "Class", ""], ["LEFT / RIGHT", "D-PAD", "Car", ""], TURN, MOOD, REV, ["ESC", "B", "Back", "back"]]


func opened() -> void:
	super()
	if rival >= Catalog.size(): rival = -1
	if game.garage_id not in shown(): filter = "all"
	room().refresh()
	# Cars bought elsewhere count as well.
	var bonuses := Trade.collect(game.profile)
	if not bonuses.is_empty(): game.toast(bonuses[-1], 3.4)


func shown() -> Array[int]:
	var out: Array[int] = []
	for i in Catalog.size():
		var fits: bool = {"all": true, "owned": game.profile.cars[i].owned, "favourites": Catalog.DATA[i].id in Trade.favourites(game.profile)}.get(filter, false)
		if fits or Catalog.class_of(i) == filter: out.append(i)
	if filter == "all":
		# By class, then by price, so neighbours are worth comparing.
		var order := Catalog.CLASSES.keys()
		out.sort_custom(func(a, b): return [order.find(Catalog.class_of(a)), Catalog.DATA[a].price] < [order.find(Catalog.class_of(b)), Catalog.DATA[b].price])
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


func build() -> void:
	var id: int = game.garage_id
	var p = game.profile
	var order := shown()
	if id not in order:
		filter = "all"
		order = shown()
	strip.sync(order, id)
	ui.begin_list(146, 482)
	row("filter", "Show", 146, true, 38)
	row("car", "Vehicle", 190, true, 48)
	var label: String = "Buy     /     " + p.money(Catalog.DATA[id].price)
	if car().owned: label = "Your current car" if p.active == id else "Drive this car"
	row("deal", label, 250, false, 46)
	row("test", "Test drive     /     free", 304, false, 40)
	if car().owned:
		var refusal := Trade.refusal(p, id)
		var offer := Trade.resale(p, id)
		row("sell", refusal if not refusal.is_empty() else "Sell     /     " + p.money(offer), 350, false, 40)
	row("compare", "Compare with", 408, true, 40)
	row("favourite", "Remove from favourites" if Catalog.DATA[id].id in Trade.favourites(p) else "Add to favourites", 454, false, 40)
	row("page:customize", "Customize", 512, false, 40, 1)
	row("page:tuning", "Workshop", 512, false, 40, 2)
	row("back", "Back", 566, false, 40)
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
		"deal": _buy()
		"test": room().begin_test(id)
		"sell": _sell()
		"compare":
			rival = posmod(rival + 1 + direction, Catalog.size() + 1) - 1
		"favourite": Trade.toggle_favourite(game.profile, id)
		_: return link(key)
	return true


func _filter(direction: int) -> void:
	var keys := FILTERS + Catalog.CLASSES.keys()
	filter = keys[posmod(keys.find(filter) + direction, keys.size())]
	if filter == "favourites" and Trade.favourites(game.profile).is_empty(): return _filter(direction)
	var list := shown()
	if game.garage_id not in list: room().show_car(list[0])


func _browse(direction: int) -> void:
	var list := shown()
	if list.is_empty(): return
	room().show_car(list[posmod(list.find(game.garage_id) + direction, list.size())])


func tab(step: int) -> bool:
	_filter(step)
	return true


func _buy() -> void:
	var p = game.profile
	var id: int = game.garage_id
	if car().owned:
		if p.active != id:
			p.buy_or_select(id)
			game.toast(Catalog.DATA[id].title + " is ready to drive")
		return
	var crowded: String = room().crowded()
	if not crowded.is_empty(): return reject(crowded)
	if p.credits < Catalog.DATA[id].price: return reject(p.money(Catalog.DATA[id].price - p.credits) + " short")
	ask("Buy the %s?" % Catalog.DATA[id].title, Catalog.DATA[id].price, _pay.bind(id))


func _pay(id: int) -> void:
	var p = game.profile
	var problem := Trade.buy(p, id, room().spaces())
	if not problem.is_empty(): return reject(problem)
	game.effects.cue("cash")
	var bonuses := Trade.collect(p)
	game.toast(bonuses[-1] if not bonuses.is_empty() else Catalog.DATA[id].title + " is yours", 3.4)
	if not p.warning.is_empty(): game.toast(p.warning, 5)


func _sell() -> void:
	var id: int = game.garage_id
	var refusal := Trade.refusal(game.profile, id)
	if not refusal.is_empty(): return reject(refusal)
	ui.confirm("Sell the %s?" % Catalog.DATA[id].title, "The dealer pays %s, with every part and all the work on it." % game.profile.money(Trade.resale(game.profile, id)), "Sell", _hand_over.bind(id))


func _hand_over(id: int) -> void:
	var got := Trade.sell(game.profile, id)
	game.effects.cue("cash")
	game.toast("%s sold   /   +%s" % [Catalog.DATA[id].title, game.profile.money(got)], 3.0)
	room().refresh()
	ui._refresh_page()


func draw() -> void:
	strip.draw(ui)
	var id: int = game.garage_id
	var entry: Dictionary = Catalog.DATA[id]
	var spec = Catalog.spec(id)
	var against := other()
	ui._stripe(700, 306, 502, 208, Color("081223ec"), 12)
	ui._text(ui.condensed, entry.title.to_upper(), 722, 340, 32, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 242)
	ui._right(ui.bold, Catalog.CLASSES[Catalog.class_of(id)].to_upper(), 1184, 326, 14, ui.ICE, 205)
	var drive := "FRONT" if spec.front_drive > 0.9 else "REAR" if spec.front_drive < 0.02 else "ALL WHEELS"
	var engine := "ELECTRIC" if spec.electric else "%d CYL" % spec.cylinders
	ui._right(ui.body, "%s  ·  %s  ·  %d GEARS" % [engine, drive, spec.gears.size()], 1184, 344, 13, ui.MUTE, 212)
	var mine: Dictionary = room().figures(id, car())
	bars(mine, room().figures(against, game.profile.cars[against]) if against != id else {}, 722, 351, 20.5)
	if against != id:
		ui.draw_rect(Rect2(730, 500, 18, 4), Color("f0a65a"))
		ui._text(ui.body, Catalog.DATA[against].title, 754, 507, 13, ui.MUTE)
	var next := ""
	for bonus: Array in Trade.BONUSES:
		if not Trade.reached(game.profile, bonus[0]):
			next = "%s: +%s" % [bonus[1], game.profile.money(bonus[2])]
			break
	ui._stripe(LEFT, 487, WIDE, 28, Color("081223ec"), 5)
	ui._text(ui.bold, "%d / %d CARS OWNED" % [game.profile.collection().size(), Catalog.collection_size()], LEFT + 8, 506, 15, ui.ICE)
	ui._right(ui.body, next, LEFT + WIDE - 8, 506, 15, ui.MUTE, 280)
