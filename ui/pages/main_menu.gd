extends "res://ui/page.gd"
## Title screen.

const Pages = preload("res://ui/pages.gd")
const Data = preload("res://missions/career_data.gd")


func _init() -> void:
	large = true
	touch_columns = 365


func build() -> void:
	var rows := [["free", "Continue drive" if game.profile.saved_pos.is_finite() else "Free drive"], ["events", "Events"], ["career", "Career"], ["garage", "Garage"]]
	for extra: Array in Pages.EXTRAS:
		if Pages.TABLE.has(extra[0]):
			rows.append(["page:" + extra[0], extra[1]])
	rows.append_array([["badinan", "Badinan Coast"], ["map", "World map"], ["page:driver", "Driver"], ["settings", "Settings"], ["controls", "Controls"], ["locale", "English" if game.profile.settings.language else "کوردی (بادینی)"], ["quit", "Quit game"]])
	var step := mini(48, 450 / rows.size())
	for i in rows.size():
		ui._add(rows[i][0], rows[i][1], 188 + i * step, step - 7)


func draw() -> void:
	ui.vehicle_caption()
	var career = game.module("career")
	if career == null:
		return
	var next: String = career.next_event()
	var y := 104.0
	if not next.is_empty():
		var event := Data.find(next)
		ui._card(Rect2(928, y, 274, 62), "red")
		ui._text(ui.bold, "NEXT IN CAREER", 946, y + 22, 13, ui.MUTE)
		ui._text(ui.condensed, event.title.to_upper(), 945, y + 49, 24, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 242)
		y += 70
	ui._card(Rect2(928, y, 274, 110))
	ui._text(ui.bold, "TODAY'S CHALLENGES", 946, y + 22, 13, ui.MUTE)
	var tasks: Array = career.tasks()
	for i in 3:
		var task: Dictionary = tasks[i]
		var line := y + 45 + i * 24
		ui._text(ui.body, task.text, 946, line, 15, ui.MUTE if task.claimed else ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 166)
		ui._right(ui.bold, "DONE" if task.claimed else "%d / %d" % [task.progress, task.goal], 1188, line, 14, ui.tone("ice"), 72)


func activate(key: String, _direction: int) -> bool:
	if key == "locale":
		game.change_setting("language", 1)
		return true
	if key == "badinan":
		game.start_mode("free", false, preload("res://world/plan.gd").START)
		return true
	if key == "quit":
		ui.confirm("Quit the game?", "Your progress is saved first.", "Quit", func(): game.command("quit"))
		return true
	return false
