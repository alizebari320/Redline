extends "res://ui/pages/stage.gd"
## Everything about the look of a car. Choices are a draft shown on the car at
## once; nothing is charged or saved until "Fit and pay" is confirmed.

const PALETTE := ["", "f53527", "b3121d", "ff487a", "ff7a1a", "eba526", "ffe14a", "b7e04a", "67e548", "1f7a4d", "0d3b2a", "22cfbd", "7fd4ff", "2366f5", "17307a", "bd4aff",
	"5a2a86", "6b3a22", "c9a36a", "e9dfc6", "f1f2ef", "b9c0c8", "92abc9", "5f6875", "202938", "0c0e12"]
## Camera for each row: angle around the car, height, distance.
const LOOK := {"wheel": [2.2, 0.08, 5.0], "wheel_size": [2.2, 0.08, 5.0], "tyre": [2.2, 0.08, 5.0], "wheel_paint": [2.2, 0.08, 5.0], "caliper_paint": [2.1, 0.06, 4.6],
	"front": [2.75, 0.10, 5.6], "rear": [0.45, 0.10, 5.6], "skirts": [1.75, 0.08, 6.0], "bonnet": [2.85, 0.45, 5.8], "roof": [2.3, 0.55, 6.2], "spoiler": [0.62, 0.30, 6.0],
	"wide": [2.45, 0.14, 6.2], "exhaust": [0.35, 0.05, 5.0], "plate": [0.15, 0.10, 5.0], "number": [2.05, 0.18, 6.2], "lamp": [2.9, 0.10, 5.6], "trim": [2.0, 0.42, 5.0], "glow": [2.1, 0.30, 7.0], "tint": [1.9, 0.22, 5.8]}
const LOOKS := 4

var section := "Paint"
var draft := {}
var mixing := "" # option whose colour is being mixed
var mix := Vector3.ZERO
var before_mix := ""
var typing := false
var typed := ""
var slot := 0
var compare := false # showing the car as it was

var _car_shown := -1
var _focused := ""


func _init() -> void:
	title = "CUSTOMIZE"
	touch_top = 192


func opened() -> void:
	super()
	mixing = ""
	typing = false
	compare = false
	_car_shown = game.garage_id
	draft = Dress.clean(game.garage_id, car().custom)
	room().refresh()


func closed() -> void:
	draft = {}


func _show() -> void:
	room().preview(car().custom if compare else draft)


func list() -> Array:
	return Dress.changes(game.garage_id, car(), draft)


func build() -> void:
	if draft.is_empty() or _car_shown != game.garage_id: opened()
	reflow = mixing.is_empty()
	if not mixing.is_empty():
		hints = [["LEFT / RIGHT", "D-PAD", "Mix", ""], ["CLICK", "", "Set on a bar", ""], ["ESC", "B", "Cancel", "back"]]
		var tall := 48 if ui.phone else 40
		for i in 3: row(["hue", "sat", "val"][i], ["Hue", "Saturation", "Brightness"][i], int(_mix_bar(i).position.y) - (54 if ui.phone else 38), true, tall)
		row("keep", "Use this colour", 536 if ui.phone else 430, false, tall)
		row("cancel", "Cancel", 592 if ui.phone else 478, false, tall)
		return
	hints = [["A - Z", "", "Up to %d letters, digits, spaces or dashes" % Dress.PLATE_LENGTH, ""], ["ENTER", "A", "Done", ""]] if typing \
		else [["Q / E", "LB RB", "Section", ""], TURN, ["X", "X", "Before and after", "extra_X"], MOOD, REV, ["ESC", "B", "Back", "back"]]
	var sections := _sections()
	if section not in sections: section = sections[0]
	ui.tabs(sections, sections.find(section), 146, WIDE)
	var y := 192
	for key in Dress.keys_in(section, game.garage_id):
		row("look_" + key, Dress.OPTIONS[key][1], y, true)
		y += 38
	var changes := list()
	var cost := Dress.total(changes)
	var label: String = "Fit and pay     /     " + game.profile.money(cost)
	if not car().owned: label = "Buy this car first"
	elif changes.is_empty(): label = "Nothing changed yet"
	row("pay", label, 502, false, 38)
	row("undo", "Undo all", 546, false, 32, 1)
	row("stock", "Factory look", 546, false, 32, 2)
	row("slot", "Look", 582, false, 32, 1)
	row("store", "Save look", 582, false, 32, 2)
	row("page:tuning", "Workshop", 618, false, 32, 1)
	row("back", "Back", 618, false, 32, 2)
	if ui.phone:
		for item: Dictionary in ui.panel:
			if item.key in ["pay", "undo", "stock", "slot", "store"]: item.pin = true
		if not _stored(slot).is_empty(): row("forget", "Delete look %d" % (slot + 1), 618, false, 32, 2)


func value(key: String) -> String:
	match key:
		"hue": return "%d°" % roundi(mix.x * 360)
		"sat": return "%d%%" % roundi(mix.y * 100)
		"val": return "%d%%" % roundi(mix.z * 100)
		"slot": return "%d %s" % [slot + 1, "saved" if not _stored(slot).is_empty() else "empty"]
	key = key.trim_prefix("look_")
	if not Dress.OPTIONS.has(key) or draft.is_empty(): return ""
	if key == "plate" and typing: return typed + "_"
	return Dress.text(key, draft[key])


func activate(key: String, direction: int) -> bool:
	if typing: _end_typing(true)
	match key:
		"pay": _pay()
		"undo":
			draft = Dress.clean(game.garage_id, car().custom)
			_show()
		"stock":
			draft = Dress.clean(game.garage_id, {})
			_show()
		"slot":
			slot = posmod(slot + direction, LOOKS)
			var saved := _stored(slot)
			if not saved.is_empty():
				draft = Dress.clean(game.garage_id, saved)
				_show()
		"store":
			_store()
		"forget": ui.confirm("Delete look %d?" % (slot + 1), "The car keeps what is fitted.", "Delete", func():
			game.profile.record("collection").looks.erase(str(slot))
			game.profile.save()
			ui._refresh_page())
		"hue", "sat", "val": _mix(key, direction * (1.0 / 72.0 if key == "hue" else 0.05), false)
		"keep": mixing = ""
		"cancel": _cancel_mix()
		_:
			if not key.begins_with("look_"): return link(key)
			_step(key.trim_prefix("look_"), direction)
	return true


func back() -> bool:
	if mixing.is_empty(): return false
	_cancel_mix()
	ui._refresh_page()
	return true


func extra(button: String) -> void:
	super(button)
	if button != "X" or not mixing.is_empty(): return
	compare = not compare
	_show()
	game.toast("As it is now" if compare else "With your changes", 1.6)


func _sections() -> Array:
	return Dress.SECTIONS.filter(func(name): return not Dress.keys_in(name, game.garage_id).is_empty())


func tab(direction: int) -> bool:
	if not mixing.is_empty(): return false
	var sections := _sections()
	section = sections[posmod(sections.find(section) + direction, sections.size())]
	return true


func _step(key: String, direction: int) -> void:
	match Dress.OPTIONS[key][2]:
		"list": draft[key] = posmod(draft[key] + direction, Dress.list_of(key).size())
		"colour": draft[key] = PALETTE[posmod(maxi(0, PALETTE.find(draft[key])) + direction, PALETTE.size())]
		"number": draft[key] = posmod(draft[key] + 1 + direction, 101) - 1
		"text":
			# Without a keyboard, step through generated plates.
			var ch := "ABCDEFGHJKLMNPRSTUVWXYZ"
			draft[key] = "%s%s %02d%s" % [ch[randi() % ch.length()], ch[randi() % ch.length()], randi() % 100, ch[randi() % ch.length()]] if direction > 0 else ""
	compare = false
	_show()


func input(event: InputEvent) -> bool:
	if typing: return _type(event)
	if not mixing.is_empty() and event is InputEventMouse:
		var at: Vector2 = (event.position - ui.inset) / ui.unit
		var pressed: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			or event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT
		for i in 3:
			if pressed and _mix_bar(i).has_point(at):
				_mix(["hue", "sat", "val"][i], clampf((at.x - LEFT - 6) / (WIDE - 12), 0, 1), true)
				ui.focus = i
				return true
	if event is InputEventKey and event.pressed and not event.echo or event is InputEventJoypadButton and event.pressed:
		var code: int = event.keycode if event is InputEventKey else {JOY_BUTTON_A: KEY_ENTER}.get(event.button_index, 0)
		var key := _focus()
		if code in [KEY_ENTER, KEY_KP_ENTER] and Dress.OPTIONS.has(key):
			if key != "plate" or event is InputEventKey: return choose("look_" + key)
	return super(event)


## Enter, or a tap on the name: mix a colour or type the number plate.
func choose(row_key: String) -> bool:
	var key := row_key.trim_prefix("look_")
	if key == row_key or not Dress.OPTIONS.has(key) or not mixing.is_empty(): return false
	if Dress.OPTIONS[key][2] == "colour":
		_begin_mix(key)
		return true
	if key != "plate": return false
	typing = true
	typed = draft.plate
	ui.type_into("Number plate, up to %d letters and digits" % Dress.PLATE_LENGTH, typed, Dress.PLATE_LENGTH, func(): return typed + "_", func(): return typing)
	ui._refresh_page()
	return true


func touch_buttons() -> Array:
	var out := super()
	var key := _focus()
	if not mixing.is_empty(): return [["Cancel", "back"], ["Use this colour", "keep"]]
	if Dress.OPTIONS.has(key):
		if Dress.OPTIONS[key][2] == "colour": out.insert(1, ["Mix a colour", "choose"])
		elif key == "plate": out.insert(1, ["Type the plate", "choose"])
	return out


## The bar of one channel in the colour mixer.
func _mix_bar(i: int) -> Rect2:
	return Rect2(LEFT, 260 + i * 108, WIDE, 40) if ui.phone else Rect2(LEFT, 274 + i * 60, WIDE, 9).grow_individual(0, 6, 0, 1)


func _begin_mix(key: String) -> void:
	mixing = key
	before_mix = draft[key]
	var from: Color = Color(before_mix) if not before_mix.is_empty() else game.profile.paint(game.garage_id)
	mix = Vector3(from.h, from.s, from.v)
	draft[key] = from.to_html(false)
	compare = false
	_show()
	ui.focus = 0
	ui._refresh_page()


func _mix(channel: String, amount: float, absolute: bool) -> void:
	var i: int = ["hue", "sat", "val"].find(channel)
	mix[i] = amount if absolute else mix[i] + amount
	mix[i] = fposmod(mix[i], 1.0) if i == 0 and not absolute else clampf(mix[i], 0.0, 1.0)
	draft[mixing] = Color.from_hsv(mix.x, mix.y, mix.z).to_html(false)
	_show()


func _cancel_mix() -> void:
	draft[mixing] = before_mix
	mixing = ""
	_show()


func _type(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed or event is InputEventJoypadButton and event.pressed: _end_typing(true)
	if not event is InputEventKey or not event.pressed: return true
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER: _end_typing(true)
		KEY_ESCAPE: _end_typing(false)
		KEY_BACKSPACE: typed = typed.left(-1)
		_:
			# A trailing space is kept while typing and trimmed at the end.
			var next: String = typed + char(event.unicode).to_upper() if event.unicode > 31 else typed
			if next.length() <= Dress.PLATE_LENGTH and Dress.plate_text(next + "X" if next.ends_with(" ") and next.length() < Dress.PLATE_LENGTH else next).length() >= next.strip_edges().length(): typed = next.lstrip(" -")
	return true


func _end_typing(keep: bool) -> void:
	typing = false
	if keep: draft.plate = Dress.plate_text(typed)
	_show()
	ui._refresh_page()


func _pay() -> void:
	if not car().owned: return reject("Buy this car first")
	var changes := list()
	if changes.is_empty(): return reject("Nothing changed yet")
	if game.profile.credits < Dress.total(changes): return reject("Insufficient credits")
	ask("Fit these changes?", Dress.total(changes), _fit)


func _fit() -> void:
	var problem := Dress.buy(game.profile, game.garage_id, draft)
	if not problem.is_empty(): return reject(problem)
	draft = Dress.clean(game.garage_id, car().custom)
	compare = false
	game.effects.cue("cash")
	game.toast(game.profile.warning if not game.profile.warning.is_empty() else "Fitted")
	_show()


# --- Saved looks, shared by all cars

func _stored(index: int) -> Dictionary:
	var looks: Variant = game.profile.record("collection").get("looks")
	var entry: Variant = looks.get(str(index)) if looks is Dictionary else null
	return entry if entry is Dictionary else {}


func _store() -> void:
	var record: Dictionary = game.profile.record("collection")
	if not record.get("looks") is Dictionary: record.looks = {}
	record.looks[str(slot)] = draft.duplicate()
	game.profile.save()
	game.toast("Saved as look %d" % (slot + 1))


## The option of the selected row, or "" on the buttons below.
func _focus() -> String:
	return ui.panel[ui.focus].key.trim_prefix("look_") if ui.focus < ui.panel.size() and ui.panel[ui.focus].key.begins_with("look_") else ""


func draw() -> void:
	var key := _focus()
	if key != _focused:
		_focused = key
		if LOOK.has(key): room().look(LOOK[key][0], LOOK[key][1], LOOK[key][2] * 1.18)
	if not mixing.is_empty():
		ui._text(ui.bold, Dress.OPTIONS[mixing][1].to_upper(), LEFT, 180, 22, ui.ICE)
		ui._stripe(LEFT + 250, 160, 220, 34, Color(draft[mixing]))
		for i in 3:
			var steps := 36
			var bar := _mix_bar(i) if ui.phone else Rect2(LEFT, 274 + i * 60, WIDE, 9)
			for k in steps:
				var t := (k + 0.5) / steps
				var tint: Color = [Color.from_hsv(t, 0.9, 0.95), Color.from_hsv(mix.x, t, mix.z), Color.from_hsv(mix.x, mix.y, t)][i]
				ui.draw_rect(Rect2(LEFT + WIDE * float(k) / steps, bar.position.y, WIDE / float(steps) + 0.6, bar.size.y), tint)
			ui.draw_rect(Rect2(LEFT + mix[i] * WIDE - 3, bar.position.y - 3, 6, bar.size.y + 6), ui.WHITE)
		return
	for item in ui.panel:
		var option: String = item.key.trim_prefix("look_")
		if ui.row_shown(item) and Dress.OPTIONS.has(option) and Dress.OPTIONS[option][2] == "colour":
			var stock: Color = Color(game.profile.SWATCHES[car().paint]) if option == "paint" else Color("55606c")
			swatch(Vector2(LEFT + WIDE + 24, ui.row_rect(item).get_center().y), draft[option], stock)
	_bill()


## What has changed and what each change costs.
func _bill() -> void:
	var changes := list()
	var rows := mini(changes.size(), 9)
	var top := 604.0 - rows * 22.0
	if changes.is_empty(): return
	ui._stripe(812, top - 34, 392, rows * 22 + 66, Color("081223e6"), 8)
	ui._text(ui.bold, "YOUR CHANGES" if not compare else "SHOWING THE CAR AS IT IS", 836, top - 12, 15, ui.ICE)
	for i in rows:
		var item: Dictionary = changes[i]
		var text: String = "%s:  %s" % [item.label, item.text] if i < 8 or changes.size() == 9 else "and %d more" % (changes.size() - 8)
		ui._text(ui.body, text, 836, top + 10 + i * 22, 16, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 250)
		if i < 8 or changes.size() == 9: ui._right(ui.bold, game.profile.money(item.price) if item.price > 0 else "OWNED" if Dress.OPTIONS[item.key][2] == "list" and not item.text == "Factory" else "FREE", 1184, top + 10 + i * 22, 15, ui.MUTE, 100)
	var cost := Dress.total(changes)
	ui._right(ui.bold, "TOTAL   " + game.profile.money(cost), 1184, top + 18 + rows * 22, 18, ui.ICE if cost <= game.profile.credits else Color("ff8d7a"), 300)
