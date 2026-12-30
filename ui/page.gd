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

## Esc. Return true to stay on the page.
func back() -> bool: return false

## Raw input before the menu sees it. Return true to consume it.
func input(_event: InputEvent) -> bool: return false

func opened() -> void: pass

func closed() -> void: pass
