extends "res://ui/pages/stage.gd"
## Workshop: performance parts and the set-up sheet. The panel shows figures
## measured in the simulation, for the car now and with the selected change.

const PART_TITLES := {"engine": "Engine", "turbo": "Turbo", "tires": "Tyres", "brakes": "Brakes", "suspension": "Suspension", "weight": "Weight reduction", "nitro": "Nitrous system"}
const PART_HELP := {"engine": "More torque at every speed", "turbo": "More torque, shaped by the induction below", "tires": "Grip for corners, braking and launches", "brakes": "Shorter stops",
	"suspension": "Grip and quicker answers to the wheel", "weight": "Helps everything", "nitro": "A stronger push and a larger bottle"}
const VARIANTS := {"induction": ["Induction", Tuning.INDUCTION], "compound": ["Tyre compound", Tuning.COMPOUNDS], "swap": ["Engine swap", Tuning.SWAPS]}

var sheet_open := false # set-up instead of parts
var pick := {}
var preset := 0
var undo := {}

var _shown := ""
var _now := {}
var _next := {}
var _wait := 0
var _dirty := false


func _init() -> void:
	title = "WORKSHOP"
	hints = [["Q / E", "LB RB", "Parts or set-up", ""], ["LEFT / RIGHT", "D-PAD", "Adjust", ""], ["ENTER", "A", "Buy or fit", "choose"], TURN, REV, ["ESC", "B", "Back", "back"]]


func opened() -> void:
	super()
	undo = car().tuning.duplicate(true)
	_reset_picks()
	_shown = ""
	_dirty = false
	room().refresh()


func closed() -> void:
	# Sliders are free, so they are saved once on the way out.
	if _dirty: game._save()
	_dirty = false


func sheet() -> Dictionary:
	return Tuning.clean(car().tuning, Catalog.spec(game.garage_id))


func _reset_picks() -> void:
	var t := sheet()
	for key in VARIANTS: pick[key] = t[key]


func build() -> void:
	ui.tabs(["Parts", "Set-up"], int(sheet_open), 146, WIDE)
	var y := 188
	if not sheet_open:
		for part in PART_TITLES:
			row(part, PART_TITLES[part], y, false, 31)
			y += 34
		for part: String in Tuning.PARTS:
			row("kit_" + part, Tuning.PARTS[part].title, y, false, 31)
			y += 34
		for key in VARIANTS:
			if key != "compound" and Catalog.spec(game.garage_id).electric: continue
			row(key, VARIANTS[key][0], y, true, 31)
			y += 34
	else:
		row("preset", "Preset", y, true, 30)
		y += 32
		for key: String in Tuning.SLIDERS:
			row("set_" + key, Tuning.SLIDERS[key][0], y, true, 30)
			y += 32
		row("undo", "Undo set-up changes", y, false, 31, 1)
		row("reset", "Factory set-up", y, false, 31, 2)
	row("page:customize", "Customize", 612, false, 34, 1)
	row("back", "Back", 612, false, 34, 2)


func value(key: String) -> String:
	var p = game.profile
	if PART_TITLES.has(key):
		var stage: int = car()[key]
		return "MAX" if stage >= 3 else "Stage %d  /  %s" % [stage + 1, p.money(p.price(game.garage_id, key))]
	if key.begins_with("kit_"):
		var kind := key.trim_prefix("kit_")
		var stage: int = sheet()["diff_kit" if kind == "diff" else kind]
		var price := Tuning.part_price(kind, stage)
		if price == 0: return "MAX"
		return "Stage %d  /  %s" % [stage + 1, p.money(price)] if Tuning.PARTS[kind].prices.size() > 1 else p.money(price)
	if VARIANTS.has(key):
		var option: Dictionary = VARIANTS[key][1][pick[key]]
		return option.title
	if key == "preset": return Tuning.PRESETS.keys()[preset].capitalize()
	if key.begins_with("set_"):
		var slider := key.trim_prefix("set_")
		if not Tuning.unlocked(slider, car()): return "Needs " + {"gearbox": "transmission", "brakes": "brakes", "suspension": "suspension", "aero": "a spoiler", "diff": "differential", "nitro": "nitrous"}[Tuning.SLIDERS[slider][6]]
		return Tuning.text(slider, sheet()[slider])
	return ""


func activate(key: String, direction: int) -> bool:
	var id: int = game.garage_id
	var known: bool = PART_TITLES.has(key) or VARIANTS.has(key) or key.begins_with("kit_") or key.begins_with("set_") or key in ["preset", "undo", "reset"]
	if not known: return link(key)
	if not car().owned:
		reject("Buy this car first")
		return true
	if PART_TITLES.has(key):
		if car()[key] >= 3: reject("Fully upgraded")
		elif game.profile.credits < game.profile.price(id, key): reject("Insufficient credits")
		else: ask("Fit %s stage %d?" % [PART_TITLES[key].to_lower(), car()[key] + 1], game.profile.price(id, key), func():
			if game.profile.tune(id, key): _bought(PART_TITLES[key] + " fitted"))
	elif key.begins_with("kit_"):
		_purchase(key.trim_prefix("kit_"), 0)
	elif VARIANTS.has(key):
		var options: Array = VARIANTS[key][1]
		var next: int = posmod(pick[key] + direction, options.size())
		while key == "swap" and not Tuning.swap_fits(Catalog.spec(id), next): next = posmod(next + direction, options.size())
		pick[key] = next
	else:
		if key == "preset":
			preset = posmod(preset + direction, Tuning.PRESETS.size())
			Tuning.preset(car(), Tuning.PRESETS.keys()[preset])
		elif key == "undo":
			for slider in Tuning.SLIDERS:
				if undo.has(slider): car().tuning[slider] = undo[slider]
				else: car().tuning.erase(slider)
		elif key == "reset": Tuning.reset(car())
		elif not Tuning.adjust(car(), key.trim_prefix("set_"), direction): reject("This needs a part first")
		_dirty = true
		room().preview(car().custom)
	return true


func previews(key: String) -> bool: return PART_TITLES.has(key) or key.begins_with("kit_")


func choose(key: String) -> bool:
	if not VARIANTS.has(key): return false
	_purchase(key, pick[key])
	return true


func touch_buttons() -> Array:
	var key: String = ui.panel[ui.focus].key if ui.focus < ui.panel.size() else ""
	return super().filter(func(item): return item[1] != "choose" or previews(key) or VARIANTS.has(key))


func tab(_step: int) -> bool:
	sheet_open = not sheet_open
	_now = {} # figures of the other tab
	return true


## ENTER on a variant buys or fits it; the arrows only choose.
func input(event: InputEvent) -> bool:
	var code := 0
	if event is InputEventKey and event.pressed and not event.echo: code = event.keycode
	elif event is InputEventJoypadButton and event.pressed:
		code = {JOY_BUTTON_A: KEY_ENTER}.get(event.button_index, 0)
	var key: String = ui.panel[ui.focus].key if ui.focus < ui.panel.size() else ""
	if code in [KEY_ENTER, KEY_KP_ENTER] and VARIANTS.has(key):
		_purchase(key, pick[key])
		ui._refresh_page()
		return true
	return super(event)


func _purchase(kind: String, index: int) -> void:
	if not car().owned: return reject("Buy this car first")
	var price := Tuning.part_price(kind, sheet()["diff_kit" if kind == "diff" else kind]) if Tuning.PARTS.has(kind) \
		else (0 if Tuning.has_part(car(), kind, index) else int(VARIANTS[kind][1][index].price))
	if price > game.profile.credits: return reject("Insufficient credits")
	var name: String = Tuning.PARTS[kind].title if Tuning.PARTS.has(kind) else VARIANTS[kind][1][index].title
	ask("Fit the %s?" % name.to_lower(), price, func():
		var problem := Tuning.buy(game.profile, game.garage_id, kind, index)
		if problem.is_empty(): _bought("Fitted")
		else: reject(problem))


func _bought(text: String) -> void:
	_reset_picks()
	game.effects.cue("cash")
	game.toast(game.profile.warning if not game.profile.warning.is_empty() else text)
	room().refresh()


## The car with the selected row bought or fitted, or {} when nothing would change.
func _candidate(key: String) -> Dictionary:
	var next: Dictionary = car().duplicate(true)
	if PART_TITLES.has(key):
		if next[key] >= 3: return {}
		next[key] += 1
	elif key.begins_with("kit_"):
		var field := "diff_kit" if key == "kit_diff" else key.trim_prefix("kit_")
		if sheet()[field] >= Tuning.PARTS[key.trim_prefix("kit_")].prices.size(): return {}
		next.tuning[field] = sheet()[field] + 1
	elif VARIANTS.has(key):
		if sheet()[key] == pick[key]: return {}
		next.tuning[key] = pick[key]
	elif sheet_open:
		# Compare the sheet with the factory set-up instead.
		for slider in Tuning.SLIDERS: next.tuning.erase(slider)
	else: return {}
	return next


func draw() -> void:
	var key: String = ui.panel[ui.focus].key if ui.focus < ui.panel.size() else ""
	var state := "%d %s %s" % [game.garage_id, key if not sheet_open else "", JSON.stringify([car().tuning, pick])] + str(PART_TITLES.keys().map(func(part): return car()[part]))
	if state != _shown:
		# Measuring takes a moment: wait until the selection rests.
		_shown = state
		_wait = 8
	elif _wait > 0:
		_wait -= 1
		if _wait == 0 or _now.is_empty():
			_now = room().figures(game.garage_id, car())
			var next := _candidate(key)
			_next = room().figures(game.garage_id, next) if not next.is_empty() else {}
	ui._stripe(700, 398, 502, 254, Color("081223ec"), 12)
	ui._text(ui.condensed, Catalog.DATA[game.garage_id].title.to_upper(), 730, 430, 30, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 250)
	if not _now.is_empty():
		if not sheet_open:
			bars(_next if not _next.is_empty() else _now, _now if not _next.is_empty() else {}, 722, 446, 26)
			ui._right(ui.bold, "WITH THIS PART" if not _next.is_empty() else "AS IT IS", 1184, 426, 14, ui.ICE, 200)
		else:
			bars(_now, _next, 722, 446, 26)
			ui._right(ui.bold, "AGAINST FACTORY SET-UP", 1184, 426, 14, ui.ICE, 220)
	ui._text(ui.body, _help(key), 730, 643, 15, ui.MUTE, HORIZONTAL_ALIGNMENT_LEFT, 450)


func _help(key: String) -> String:
	if PART_HELP.has(key): return PART_HELP[key]
	if key.begins_with("kit_"): return Tuning.PARTS[key.trim_prefix("kit_")].about
	if key.begins_with("set_"): return Tuning.SLIDERS[key.trim_prefix("set_")][7]
	if VARIANTS.has(key):
		var option: Dictionary = VARIANTS[key][1][pick[key]]
		var price: String = "fitted" if sheet()[key] == pick[key] else "owned" + (", ENTER to fit" if not ui.touch else "") if Tuning.has_part(car(), key, pick[key]) else game.profile.money(option.price) + (", ENTER to buy" if not ui.touch else "")
		return option.get("about", option.title) + "    /    " + price
	return ""
