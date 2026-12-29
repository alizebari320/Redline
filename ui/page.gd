extends RefCounted
## One menu screen. List the script in ui/pages.gd under its page name, then open
## it with game.command("page:<name>"). Rows are added through ui._add(...), which
## gives keyboard, mouse and gamepad navigation; draw extras with ui._text etc.
## Coordinates are a 1280 x 720 design space that scales to every resolution.

var ui # interface.gd
var game # main.gd
var title := ""
var footer := ""
## Page to return to with Esc. Empty returns to wherever the page was opened from.
var parent := ""
## True keeps the 3D scene visible; false draws the opaque map-style backdrop.
var scenic := true


func build() -> void: pass

func draw() -> void: pass

## Text on the right of an adjustable row.
func value(_key: String) -> String: return ""

## A row was chosen, or stepped left (-1) or right (1). Return true if handled.
func activate(_key: String, _direction: int) -> bool: return false

## Raw input before the menu sees it. Return true to consume it.
func input(_event: InputEvent) -> bool: return false

func opened() -> void: pass

func closed() -> void: pass
