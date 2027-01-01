extends "res://ui/page.gd"
## Garages and businesses to claim, and everything there is to find in the bay.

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
	if _tab < 2: hints.push_front(["ENTER", "A", "Claim or visit" if _tab == 0 else "Claim", ""])
	var ids := _ids()
	for i in ids.size():
		var place := Estate.of(ids[i])
		var owned: bool = _estate().owns(ids[i])
		var row: Dictionary = ui._add(ids[i], place.title, 200 + i * 78, 70, 560, false, game.roads.district(place.at))
		row.badge = "OWNED" if owned else "CLAIM"


func tab(step: int) -> bool:
	_tab = posmod(_tab + step, TABS.size())
	return true


func activate(key: String, _direction: int) -> bool:
	if key not in _ids(): return false
	var estate = _estate()
	if not estate.owns(key):
		var problem: String = estate.claim(key)
		game.toast(problem if problem else Estate.of(key).title + " is yours")
	elif _tab == 0 and not estate.travel(key):
		game.toast("Finish what you are doing first")
	return true


func draw() -> void:
	var estate = _estate()
	if _tab == 2:
		_found(estate)
		return
	var ids := _ids()
	var owned := ids.filter(estate.owns).size()
	var key: String = ui.action_name("interact")
	ui._card(Rect2(700, 200, 502, 232))
	ui._text(ui.bold, "GARAGES OWNED" if _tab == 0 else "BUSINESSES OWNED", 724, 236, 14, ui.MUTE)
	ui._text(ui.condensed, "%d / %d" % [owned, ids.size()], 722, 286, 44)
	if _tab == 0:
		ui._para(ui.body, "Claim a garage here or press %s at its blue sign. Select a garage you own to start a free drive there." % key, 724, 326, 17, ui.MUTE, 450, 4)
	else:
		ui._para(ui.body, "Claim a business here or press %s at its yellow sign. Each one counts toward your property total." % key, 724, 326, 17, ui.MUTE, 450, 4)


func _found(estate) -> void:
	var book: Dictionary = estate.book()
	var groups := [["SIGHTS", book.sights.size(), Estate.SIGHTS.size(), 70.0], ["DISTRICTS", book.districts.size(), Estate.districts().size(), 454.0], ["HIDDEN TAGS", book.tags.size(), Estate.TAGS.size(), 838.0]]
	for group: Array in groups:
		ui._card(Rect2(group[3], 200, 364, 440))
		ui._text(ui.bold, group[0], group[3] + 22, 234, 14, ui.MUTE)
		ui._text(ui.condensed, "%d / %d" % [group[1], group[2]], group[3] + 21, 276, 36)
	_names(Estate.SIGHTS.keys().map(func(id): return Estate.SIGHTS[id][0] if id in book.sights else ""), "Not found yet", 92.0)
	_names(Estate.districts().map(func(name): return name if name in book.districts else ""), "Not visited yet", 476.0)
	ui._para(ui.body, "Red emblems float above roads all over the bay. Drive through each one to collect it and earn %d XP." % Estate.TAG_XP, 860, 314, 17, ui.MUTE, 320, 8)


## Names already found, in two columns when one would leave the card.
func _names(names: Array, unknown: String, x: float) -> void:
	var rows := 16 if names.size() <= 16 else ceili(names.size() * 0.5)
	var wide := 330.0 if names.size() <= 16 else 162.0
	var step := minf(23.0, 320.0 / rows)
	for i in names.size():
		var found: bool = not names[i].is_empty()
		ui._text(ui.body, names[i] if found else unknown, x + (i / rows) * (wide + 6.0), 306.0 + (i % rows) * step, 16 if wide > 200.0 else 13, ui.WHITE if found else ui.MUTE, HORIZONTAL_ALIGNMENT_LEFT, wide)
