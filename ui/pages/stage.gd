extends "res://ui/page.gd"
## Shared by the pages that show a car on the showroom stage: turning and zooming
## the camera, lighting, sound, column layout and comparison bars.

const Catalog = preload("res://vehicles/catalog.gd")
const Dress = preload("res://vehicles/customization.gd")
const Tuning = preload("res://vehicles/tuning.gd")
const Trade = preload("res://vehicles/dealership.gd")
const TURN := ["DRAG", "RS", "Turn", ""]
const MOOD := ["Y", "Y", "Lighting", "extra_Y"]
const REV := ["V", "R3", "Engine", "extra_V"]
const LEFT := 70
const WIDE := 477
## key, label, unit, value of an empty bar, value of a full bar
const BARS := [
	["top", "TOP SPEED", "KM/H", 120.0, 360.0],
	["to_100", "0-100 KM/H", "S", 7.0, 1.2],
	["quarter", "400 M", "S", 17.0, 8.0],
	["lateral_g", "CORNERING", "G", 1.4, 3.2],
	["braking", "100-0 KM/H", "M", 32.0, 10.0],
	["power", "POWER", "KW", 0.0, 1300.0],
	["mass", "WEIGHT", "KG", 2300.0, 600.0],
]

var _dragging := false


func room():
	return game.module("showroom")

func car() -> Dictionary:
	return game.profile.cars[game.garage_id]


func opened() -> void:
	_dragging = false


## A row in the left column; column 0 is full width, 1 and 2 are its halves.
func row(key: String, text: String, y: int, adjustable: bool = false, height: int = 34, column: int = 0) -> Dictionary:
	var out: Dictionary = ui._add(key, text, y, height, WIDE if column == 0 else 234, adjustable)
	if column == 2: out.rect.position.x = LEFT + 243
	return out


## Ask before spending. Free changes are made at once.
func ask(title_text: String, price: int, action: Callable) -> void:
	if price <= 0:
		action.call()
		return
	ui.confirm(title_text, "%s of your %s." % [game.profile.money(price), game.profile.money(game.profile.credits)], "Pay", func():
		action.call()
		ui._refresh_page())


func extra(button: String) -> void:
	if button == "Y": game.toast("Lighting: " + room().next_mood(), 1.4)
	elif button == "V": room().rev_engine()


func pinch(at: Vector2, factor: float, _slide: Vector2) -> void:
	if at.x > 560: room().zoom((1.0 - factor) * room().reach)


func let_go() -> void: _dragging = false


## Links between these pages. Returning to one already visited unwinds the way back.
func link(key: String) -> bool:
	var at: int = game._opened_from.find(key.trim_prefix("page:"))
	if not key.begins_with("page:") or at < 0: return false
	game._opened_from.resize(at)
	game._screen(key.trim_prefix("page:"))
	return true


func reject(text: String) -> void:
	game.toast(text, 2.6)
	game.effects.cue("tick")


func input(event: InputEvent) -> bool:
	if event is InputEventMouse:
		var at: Vector2 = (event.position - ui.inset) / ui.unit
		if event is InputEventMouseButton:
			if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and at.x > 590:
				if event.pressed: room().zoom(-0.4 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.4)
				return true
			if event.button_index == MOUSE_BUTTON_LEFT:
				_dragging = event.pressed and at.x > 590
				return _dragging
		if event is InputEventMouseMotion and _dragging:
			if not event.button_mask & MOUSE_BUTTON_MASK_LEFT: _dragging = false
			else: room().orbit(event.relative * Vector2(0.008, 0.006))
			return true
		return false
	var code := 0
	if event is InputEventKey and event.pressed: code = event.keycode
	elif event is InputEventJoypadButton and event.pressed:
		code = {JOY_BUTTON_RIGHT_STICK: KEY_V}.get(event.button_index, 0)
	match code:
		KEY_COMMA: room().orbit(Vector2(-0.16, 0))
		KEY_PERIOD: room().orbit(Vector2(0.16, 0))
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: room().zoom(-0.4)
		KEY_MINUS, KEY_KP_SUBTRACT: room().zoom(0.4)
		KEY_V: room().rev_engine()
		_: return false
	return true


func number_text(key: String, value: float) -> String:
	return ("%.2f" if key in ["to_100", "lateral_g"] else "%.1f" if key in ["quarter", "braking"] else "%.0f") % value


## Bars for one car, with another as a thin line under each and its difference.
func bars(now: Dictionary, other: Dictionary, x: float, y: float, step: float = 29.0) -> void:
	for i in BARS.size():
		var bar: Array = BARS[i]
		var at := y + i * step
		var a: float = now.get(bar[0], 99.0)
		var share := clampf(inverse_lerp(bar[3], bar[4], a), 0.02, 1.0)
		ui._text(ui.bold, bar[1], x, at + 12, 14, ui.MUTE, HORIZONTAL_ALIGNMENT_LEFT, 108)
		ui.draw_rect(Rect2(x + 112, at + 3, 210, 8), Color("26364a"))
		ui.draw_rect(Rect2(x + 112, at + 3, 210 * share, 8), ui.ICE)
		ui._right(ui.bold, "--" if a >= 99.0 and bar[0] == "to_100" else number_text(bar[0], a), x + 382, at + 13, 17, ui.WHITE, 54)
		ui._text(ui.body, bar[2], x + 388, at + 12, 12, ui.MUTE)
		if other.is_empty(): continue
		var b: float = other.get(bar[0], 99.0)
		ui.draw_rect(Rect2(x + 112, at + 13, 210 * clampf(inverse_lerp(bar[3], bar[4], b), 0.02, 1.0), 3), Color("f0a65a"))
		var gap := a - b
		var text := number_text(bar[0], absf(gap))
		if float(text) > 0.0:
			var better: bool = (gap > 0.0) == (bar[4] > bar[3])
			ui._right(ui.bold, ("+" if gap > 0 else "-") + text, x + 480, at + 13, 15, Color("7dea8b") if better else Color("ff8d7a"), 56)


func swatch(at: Vector2, html: String, fallback: Color) -> void:
	ui.draw_circle(at, 9.5, Color("fcfbf6"))
	ui.draw_circle(at, 8.0, Color(html) if not html.is_empty() else fallback)
