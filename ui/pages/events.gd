extends "res://ui/page.gd"
## Event browser: categories as tabs, modes as rows, and a full briefing.

const Registry = preload("res://missions/registry.gd")
const Routes = preload("res://missions/routes.gd")
const MapArt = preload("res://ui/map_art.gd")

var _category := 0


func _init() -> void:
	title = "EVENTS"
	hints = [["ENTER", "A", "Start", "choose"], ["Q / E", "LB RB", "Category", ""], ["ESC", "B", "Back", "back"]]


func build() -> void:
	ui.tabs(Registry.CATEGORIES, _category, 146, 560)
	ui.begin_list(196, 646)
	var ids := Registry.in_category(Registry.CATEGORIES[_category])
	for i in ids.size():
		var row: Dictionary = ui._add(ids[i], Registry.title(ids[i]), 196 + i * 64, 57, 560, false, Registry.TABLE[ids[i]].about)
		row.medal = _record(ids[i]).get("medal", 0)
	ui.end_list()


func _record(id: String) -> Dictionary:
	var career = game.module("career")
	var best: Dictionary = career.best("%s:%s" % [id, Registry.TABLE[id].get("route", "")]) if career else {}
	# Records from before medals existed.
	if best.is_empty() and Registry.TABLE[id].unit == "time" and game.profile.best.has(id):
		return {"value": game.profile.best[id], "medal": 1}
	return best


func tab(step: int) -> bool:
	_category = posmod(_category + step, Registry.CATEGORIES.size())
	return true


func previews(_key: String) -> bool: return true


func activate(key: String, _direction: int) -> bool:
	if not Registry.TABLE.has(key):
		return false
	game.command(key)
	return true


func draw() -> void:
	if ui.panel.is_empty():
		return
	var id: String = ui.panel[ui.focus].key
	var entry: Dictionary = Registry.TABLE[id]
	ui._card(Rect2(690, 196, 512, 450))
	ui._text(ui.condensed, entry.title.to_upper(), 712, 236, 34, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 460)
	var route: String = entry.get("route", id if MapArt.CLASSIC.has(id) else "")
	var y := 262.0
	if not route.is_empty():
		MapArt.preview(ui, game.roads, route, Rect2(712, 252, 468, 158))
		var laps := int(entry.get("laps", 1))
		var course = MapArt.course(game.roads, route)
		ui._text(ui.bold, "%s     %.1f KM%s" % [("Classic course" if MapArt.CLASSIC.has(route) else Routes.title(route)).to_upper(), course.length * laps / 1000.0, "     %d LAPS" % laps if laps > 1 else ""], 712, 434, 15, ui.MUTE, HORIZONTAL_ALIGNMENT_LEFT, 468)
		y = 440.0
	else:
		y = ui._para(ui.body, entry.about, 712, 270, 19, ui.WHITE, 460, 3) - 8
	ui._text(ui.bold, "WIN", 712, y + 28, 14, ui.tone("ice"))
	ui._text(ui.body, entry.win, 772, y + 28, 18, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 408)
	ui._text(ui.bold, "LOSE", 712, y + 56, 14, ui.tone("red"))
	ui._text(ui.body, entry.lose, 772, y + 56, 18, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 408)
	if entry.has("medals"):
		for i in 3:
			ui._medal(Vector2(724 + i * 156, y + 88), 11, 3 - i)
			ui._text(ui.bold, Registry.figure(entry.medals[i], entry.unit), 742 + i * 156, y + 94, 16, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 130)
	ui.draw_line(Vector2(712, 578), Vector2(1180, 578), Color("718ea64a"), 1)
	ui._text(ui.bold, "PRIZE", 712, 602, 14, ui.MUTE)
	ui._text(ui.display, ui.P.money(entry.payout), 711, 631, 24, ui.tone("ice"), HORIZONTAL_ALIGNMENT_LEFT, 190)
	var best := _record(id)
	ui._right(ui.bold, "YOUR BEST", 1180, 602, 14, ui.MUTE, 200)
	ui._right(ui.display, Registry.figure(best.value, entry.unit) if best.has("value") and entry.unit != "place" else ("WON" if best.has("value") else "--"), 1180, 631, 24, ui.WHITE, 240)
