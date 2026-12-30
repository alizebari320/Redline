extends "res://ui/car_page.gd"
## Garage: choose or buy a car, fit the seven upgrade parts and compare measured
## figures with the car you drive now.

const Pages = preload("res://ui/pages.gd")
const Ratings = preload("res://vehicles/performance.gd")
const CAR_VIEW := Rect2(592, 306, 640, 210)
const PART_NAMES := {"engine": "Engine", "tires": "Tires", "nitro": "Nitro", "brakes": "Brakes", "suspension": "Suspension", "weight": "Weight", "turbo": "Turbo"}
const PART_ABOUT := {
	"engine": "More torque everywhere, and a higher top speed.",
	"tires": "More grip for braking, corners and hard starts.",
	"nitro": "A longer, stronger boost.",
	"brakes": "Shorter stops that stay strong when hot.",
	"suspension": "Less roll and quicker changes of direction.",
	"weight": "A lighter car does everything better.",
	"turbo": "A strong push in the upper half of the rev range.",
}
## Label, key, unit, value for a full bar, true when less is better.
const FIGURES := [["Top speed", "top", "km/h", 380.0, false], ["0-100", "to_100", "s", 1.2, true], ["Grip", "grip", "", 100.0, false], ["Braking", "braking", "m", 12.0, true]]
const WHEELS := ["Titanium", "Bronze", "Graphite", "Silver"]
var strip := preload("res://ui/car_strip.gd").new()


func _init() -> void:
	title = "GARAGE"
	touch_bottom = 514
	hints = [["Q / E", "LB RB", "Change car", ""], ["LEFT / RIGHT", "D-PAD", "Customize", ""], ["ENTER", "A", "Select", ""], REV, ["ESC", "B", "Back", "back"]]


func input(event: InputEvent) -> bool:
	return super(event) or strip.input(ui, event, func(id): game.garage_action("car", id - game.garage_id))


func let_go() -> void: strip.cancel()


func closed() -> void:
	strip.cancel()
	strip.ids = []
	strip.offset = 0.0


func build() -> void:
	var id: int = game.garage_id
	var owned: bool = car().owned
	strip.sync(range(Catalog.size()), id)
	ui.begin_list(146, 514)
	var rows: Array = [["car", "Car", true]]
	rows.append(["buy", ("Equipped" if game.profile.active == id else "Equip car") if owned else "Buy     /     " + ui.P.money(ui.P.PRICES[id]), false])
	var condition = game.module("condition")
	if condition and owned and condition.bill(car().wear) > 0:
		rows.append(["repair", "Repair     /     " + ui.P.money(condition.bill(car().wear)), false])
	if Pages.TABLE.has("customize"):
		if owned: rows.append(["page:customize", "Paint, wheels and body", false])
	else:
		rows.append_array([["paint", "Paint", true], ["wheel", "Wheels", true], ["wing", "Rear wing", true]])
	for part: String in ui.P.PARTS:
		rows.append([part, PART_NAMES.get(part, part.capitalize()), false])
	if Pages.TABLE.has("tuning") and owned: rows.append(["page:tuning", "Workshop and set-up", false])
	if Pages.TABLE.has("dealership"):
		rows.append(["page:dealership", "Dealership", false])
	rows.append(["page:estate", "Garages and property", false])
	for i in rows.size():
		var row: Dictionary = ui._add(rows[i][0], rows[i][1], 146 + i * 42, 36, 500, rows[i][2])
		if ui.P.PARTS.has(rows[i][0]):
			row.level = int(car()[rows[i][0]])
		if rows[i][0] == "paint":
			row.swatch = game.profile.paint(id)
	ui.end_list()


func value(key: String) -> String:
	var selected := car()
	match key:
		"car": return ui.P.NAMES[game.garage_id]
		"wheel": return WHEELS[selected.wheel % WHEELS.size()]
		"paint": return "Custom" if selected.custom.has("paint") else ui.P.PAINT_NAMES[selected.paint]
		"wing": return "Fitted" if selected.wing else "Stock"
	if ui.P.PARTS.has(key):
		return "Complete" if selected[key] >= 3 else ui.P.money(game.profile.price(game.garage_id, key))
	return ""


func tab(step: int) -> bool:
	game.garage_action("car", step)
	return true


func previews(key: String) -> bool: return ui.P.PARTS.has(key)


func touch_buttons() -> Array:
	var out := super()
	var key: String = ui.panel[ui.focus].key if ui.focus < ui.panel.size() else ""
	if previews(key) and car().owned and car()[key] < 3: out.append(["Fit " + PART_NAMES.get(key, key).to_lower(), "choose"])
	return out


func activate(key: String, _direction: int) -> bool:
	if key == "repair":
		if game.module("condition").repair_owned(game.garage_id):
			game.effects.cue("cash")
			game.toast("Good as new")
		else:
			game.toast("Insufficient credits")
		return true
	if key == "buy" and not car().owned and game.profile.credits >= ui.P.PRICES[game.garage_id]:
		var id: int = game.garage_id
		ui.confirm("Buy the %s?" % ui.P.NAMES[id], "%s of your %s." % [ui.P.money(ui.P.PRICES[id]), ui.P.money(game.profile.credits)], "Buy", func():
			game.garage_action("buy", 1)
			ui._refresh_page())
		return true
	return false


static func parts_of(car: Dictionary, list: Dictionary) -> Dictionary:
	var out := {}
	for part: String in list:
		out[part] = int(car[part])
	return out


func draw() -> void:
	strip.draw(ui)
	var id: int = game.garage_id
	var selected := car()
	var spec = Catalog.spec(id)
	var focused: String = ui.panel[ui.focus].key if ui.focus < ui.panel.size() else ""
	ui._card(Rect2(690, 98, 512, 200))
	ui._text(ui.condensed, ui.P.NAMES[id].to_upper(), 712, 134, 34, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 300)
	ui._right(ui.bold, "%d / %d" % [id + 1, ui.P.NAMES.size()], 1182, 131, 16, ui.MUTE, 90)
	var layout := "Four-wheel drive" if spec.front_drive > 0.05 and spec.front_drive < 0.95 else ("Front-wheel drive" if spec.front_drive >= 0.95 else "Rear-wheel drive")
	var current := parts_of(selected, ui.P.PARTS)
	var now: Dictionary = Ratings.rating(id, current)
	ui._text(ui.bold, "%s   /   %s   /   %d hp   /   %d kg" % [ui.P.STYLES[id], layout, roundi(now.power * 1.341), roundi(now.mass)], 712, 156, 14, ui.tone("ice"), HORIZONTAL_ALIGNMENT_LEFT, 470)
	# White mark: the car you drive. Bright extension: what the selected part adds.
	var with: Dictionary = now
	if ui.P.PARTS.has(focused) and selected[focused] < 3:
		var next := current.duplicate()
		next[focused] += 1
		with = Ratings.rating(id, next)
	var mine: Dictionary = Ratings.rating(game.profile.active, parts_of(game.profile.cars[game.profile.active], ui.P.PARTS))
	for i in FIGURES.size():
		var row: Array = FIGURES[i]
		var y := 182.0 + i * 24.0
		ui._text(ui.body, row[0], 712, y, 16, ui.MUTE, HORIZONTAL_ALIGNMENT_LEFT, 90)
		var a := _share(now, row)
		var b := _share(with, row)
		ui._meter(806, y - 10, 240, 10, 1.0, Color("ffffff24"))
		ui._meter(806, y - 10, 240, 10, maxf(a, b), ui.tone("gold"))
		ui._meter(806, y - 10, 240, 10, minf(a, b), ui.tone("ice"))
		if id != game.profile.active:
			ui._stripe(806 + 240 * _share(mine, row) - 1.5, y - 14, 3, 18, ui.WHITE, 3)
		var shown: float = with.get(row[1], 0.0)
		var change: float = shown - float(now.get(row[1], 0.0))
		var text: String = ("%d" if row[1] in ["top", "grip"] else "%.1f") % shown + (" " + row[2] if not row[2].is_empty() else "")
		ui._right(ui.bold, text, 1130, y, 16, ui.WHITE, 76)
		if absf(change) >= 0.05:
			ui._right(ui.bold, ("%+d" if row[1] in ["top", "grip"] else "%+.1f") % change, 1182, y, 15, ui.tone("gold"), 48)
	var note := ""
	if PART_ABOUT.has(focused): note = PART_ABOUT[focused] if selected.owned else "Buy this car to fit parts."
	elif Catalog.preview(id): note = "Preview car. No parking space needed."
	elif id != game.profile.active: note = "White marks: your %s." % ui.P.NAMES[game.profile.active]
	else: note = "Figures are measured on a flat road with everything fitted."
	ui._text(ui.body, note, 712, 284, 15, ui.MUTE, HORIZONTAL_ALIGNMENT_LEFT, 470)


## Bars run from empty to full; for times and distances less is more.
func _share(figures: Dictionary, row: Array) -> float:
	var v: float = figures.get(row[1], 0.0)
	return (row[3] / v if v > 0.0 else 0.0) if row[4] else v / row[3]
