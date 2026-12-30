extends RefCounted
## One menu screen. List the script in ui/pages.gd under its page name, then open
## it with game.command("page:<name>"). Rows are added through ui._add(...), which
## gives keyboard, mouse and gamepad navigation; draw extras with ui._text etc.
## Coordinates are a 1280 x 720 design space that scales to every resolution.
## Put rows between ui.begin_list(top, bottom) and ui.end_list() to make them scroll,
## and call ui.tabs(names, index) in build() for tabs.

var ui # interface.gd
var game # main.gd
var title := ""
## Plain footer text. "hints" is better: it draws key caps and answers clicks.
var footer := ""
## [keyboard key, pad button, label, row key to activate on click or ""]
var hints: Array = []
## Page to return to with Esc. Empty returns to wherever the page was opened from.
var parent := ""
## True keeps the 3D scene visible; false draws the opaque map-style backdrop.
var scenic := true
## Show level and credits at the top right.
var wallet := true
## Large condensed capitals for the rows.
var large := false
## On phones the rows are enlarged between these heights (0: from the first row) and
## scroll when they do not fit. "touch_columns" is the width of two columns to use
## instead of scrolling. "reflow" false keeps the rows as build() placed them.
var reflow := true
var touch_top := 0.0
var touch_bottom := 646.0
var touch_columns := 0.0
## Shown beside the buttons at the bottom while playing by touch.
var touch_note := ""


func build() -> void: pass

func draw() -> void: pass

## Text on the right of an adjustable row.
func value(_key: String) -> String: return ""

## A row was chosen, or stepped left (-1) or right (1). Return true if handled.
func activate(_key: String, _direction: int) -> bool: return false

## Q or E, LB or RB, or a click on a tab. Return true if the rows changed.
func tab(_step: int) -> bool: return false

## Left or right on a row that is not adjustable.
func sideways(_step: int) -> void: pass

## X or Y on the keyboard or gamepad.
func extra(_button: String) -> void: pass

## Enter, or a tap on the name, of a row that the arrows only step through. Return
## true if that means something else than one step to the right.
func choose(_key: String) -> bool: return false

## True when the first tap on a row only selects it, to show what it is about.
func previews(_key: String) -> bool: return false

## Buttons at the bottom while playing by touch: [label, row key]. The way back is
## first; the others are the hints that can be clicked.
func touch_buttons() -> Array:
	var out: Array = []
	for hint: Array in hints:
		if hint.size() > 3 and not hint[3].is_empty() and not (ui.phone and hint[3] == "fullscreen"):
			if hint[3] == "back": out.push_front([hint[2], "back"])
			else: out.append([hint[2], hint[3]])
	if ui.page != "menu" and not out.any(func(item): return item[1] == "back"):
		out.push_front(["Back", "back"])
	return out

## Two fingers moved: the point between them, the change of their distance (1.0:
## none) and how far they went, in design units.
func pinch(_at: Vector2, _factor: float, _slide: Vector2) -> void: pass

## A drag of this page turned into something else.
func let_go() -> void: pass

## Esc. Return true to stay on the page.
func back() -> bool: return false

## Raw input before the menu sees it. Return true to consume it.
func input(_event: InputEvent) -> bool: return false

func opened() -> void: pass

func closed() -> void: pass
