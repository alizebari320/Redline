extends "res://ui/page.gd"
## Garages and businesses to buy, and everything there is to find in the bay.

const Estate = preload("res://missions/estate.gd")
const TABS := ["Garages", "Businesses", "Discoveries"]

var _tab := 0


func _init() -> void:
	title = "PROPERTY"


func _estate():
	return game.module("estate")


func _ids() -> Array:
	return [Estate.GARAGES.keys(), Estate.BUSINESSES.keys(), []][_tab]


func build() -> void:
	ui.tabs(TABS, _tab, 146, 1132)
	hints = [["Q / E", "LB RB", "Section", ""], ["ESC", "B", "Back", "back"]]
	if _tab < 2: hints.push_front(["ENTER", "A", "Buy or visit", ""])
	var ids := _ids()
	for i in ids.size():
		var place := Estate.of(ids[i])
		var owned: bool = _estate().owns(ids[i])
		var row: Dictionary = ui._add(ids[i], place.title, 200 + i * 78, 70, 560, false,
			"Room for %d cars" % place.slots if _tab == 0 else place.about)
		row.badge = "OWNED" if owned else ui.P.money(place.price)


func tab(step: int) -> bool:
	_tab = posmod(_tab + step, TABS.size())
	return true


func activate(key: String, _direction: int) -> bool:
	if key not in _ids(): return false
	var place := Estate.of(key)
	if not _estate().owns(key):
		if game.profile.credits < place.price:
			game.toast("You need %s more" % ui.P.money(place.price - game.profile.credits))
		else:
			ui.confirm("Buy %s?" % place.title, "%s. You keep it for good." % ui.P.money(place.price), "Buy", func(): _buy(key))
	elif _tab == 0 and not _estate().travel(key):
		game.toast("Finish what you are doing first")
	return true


func _buy(key: String) -> void:
	var problem: String = _estate().buy(key)
	game.toast(problem if problem else Estate.of(key).title + " is yours")
	if problem.is_empty(): game.effects.cue("cash")
	ui._build()


func draw() -> void:
	var estate = _estate()
	if _tab == 2:
		_found(estate)
		return
	ui._card(Rect2(700, 200, 502, 232))
	if _tab == 0:
		var parked: int = game.profile.cars.filter(func(car): return car.owned).size()
		ui._text(ui.bold, "PARKING SPACES", 724, 236, 14, ui.MUTE)
		ui._text(ui.condensed, "%d / %d" % [parked, estate.capacity()], 722, 286, 44)
		ui._para(ui.body, "A new car needs a free space. Choose a garage you own to drive from there, or stop at its blue sign and %s." % ("tap USE" if ui.touch else "press the interact key"), 724, 326, 17, ui.MUTE, 450, 4)
	else:
		ui._text(ui.bold, "HOW IT WORKS", 724, 236, 14, ui.MUTE)
		ui._para(ui.body, "Each business pays you back in its own way from the moment you own it. Yellow signs on the road mark them.", 724, 270, 17, ui.MUTE, 450, 4)


func _found(estate) -> void:
	var book: Dictionary = estate.book()
	var groups := [["SIGHTS", book.sights.size(), Estate.SIGHTS.size(), 70.0], ["DISTRICTS", book.districts.size(), Estate.districts().size(), 454.0], ["HIDDEN TAGS", book.tags.size(), Estate.TAGS.size(), 838.0]]
	for group: Array in groups:
		ui._card(Rect2(group[3], 200, 364, 440))
		ui._text(ui.bold, group[0], group[3] + 22, 234, 14, ui.MUTE)
		ui._text(ui.condensed, "%d / %d" % [group[1], group[2]], group[3] + 21, 276, 36)
	var y := 306.0
	for id: String in Estate.SIGHTS:
		var seen: bool = id in book.sights
		ui._text(ui.body, Estate.SIGHTS[id][0] if seen else "Not found yet", 92, y, 16, ui.WHITE if seen else ui.MUTE, HORIZONTAL_ALIGNMENT_LEFT, 330)
		y += 23
	y = 306.0
	for name: String in Estate.districts():
		var seen: bool = name in book.districts
		ui._text(ui.body, name if seen else "Not visited yet", 476, y, 16, ui.WHITE if seen else ui.MUTE, HORIZONTAL_ALIGNMENT_LEFT, 330)
		y += 20.5
	ui._para(ui.body, "Red emblems float above roads all over the bay. Drive through one to collect it. Each pays %s, and the last one %s more." % [ui.P.money(Estate.TAG_PAY), ui.P.money(Estate.ALL_TAGS_PAY)], 860, 314, 17, ui.MUTE, 320, 8)
