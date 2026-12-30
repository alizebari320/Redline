extends "res://ui/page.gd"
## Pause menu, with the state of the running event beside it.

const Registry = preload("res://missions/registry.gd")


func _init() -> void:
	title = "PAUSED"
	large = true
	touch_columns = 365


func build() -> void:
	var rows := [["resume", "Resume"], ["restart", "Restart event" if game.mode != "free" else "Return to harbor"], ["map", "Map"], ["photo", "Photo mode"],
		["settings", "Settings"], ["controls", "Controls"], ["menu", "Save and exit to menu"], ["quit", "Quit game"]]
	if game.mode == "online":
		rows[1] = ["page:lobby", "Lobby and chat"]
	elif game.module("replay") and game.module("replay").can_watch():
		rows.insert(4, ["page:replays", "Watch replay"])
	for i in rows.size():
		ui._add(rows[i][0], rows[i][1], 166 + i * 54)
	hints = [["ENTER", "A", "Select", ""], ["ESC", "B", "Resume", "back"]]


func draw() -> void:
	ui.vehicle_caption()
	if game.mode == "free":
		return
	var entry: Dictionary = Registry.TABLE.get(game.mode, {})
	var activity = game.activity
	var career = game.module("career")
	var event: Dictionary = career.active if career else {}
	var need: String = career.needs_text(event) if career and not event.is_empty() else ""
	var marks: Variant = activity.get("medals") if activity else null
	var medals: bool = marks is Array and marks.size() == 3
	ui._card(Rect2(828, 166, 374, 220 if medals else (166 if not need.is_empty() else 140)))
	ui._text(ui.bold, Registry.title(game.mode).to_upper() if not event.is_empty() else "THIS EVENT", 850, 194, 14, ui.MUTE)
	ui._text(ui.condensed, event.get("title", Registry.title(game.mode)).to_upper(), 849, 228, 30, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 330)
	ui._text(ui.bold, "WIN", 850, 262, 13, ui.tone("ice"))
	ui._text(ui.body, entry.get("win", ""), 904, 262, 16, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 280)
	ui._text(ui.bold, "LOSE", 850, 288, 13, ui.tone("red"))
	ui._text(ui.body, entry.get("lose", ""), 904, 288, 16, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 280)
	if not need.is_empty():
		ui._text(ui.bold, "ALSO", 850, 314, 13, ui.tone("gold"))
		ui._text(ui.body, need, 904, 314, 16, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 280)
	if medals:
		for i in 3:
			ui._medal(Vector2(862 + i * 110, 358), 11, 3 - i)
			ui._text(ui.bold, Registry.figure(marks[i], activity.options.get("unit", "time")), 880 + i * 110, 364, 15, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 84)


func activate(key: String, _direction: int) -> bool:
	if key == "quit":
		ui.confirm("Quit the game?", "Free drive is saved. An event in progress is lost.", "Quit", func(): game.command("quit"))
		return true
	if key == "menu" and game.mode != "free":
		ui.confirm("Leave this event?", "Its progress is lost. Everything you own is saved.", "Leave", func(): game.command("menu"))
		return true
	return false
