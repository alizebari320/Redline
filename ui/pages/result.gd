extends "res://ui/page.gd"
## What an event changed: medal, figures, prize, experience and what opens next.

const Data = preload("res://missions/career_data.gd")
const Registry = preload("res://missions/registry.gd")
const Drivers = preload("res://missions/drivers.gd")


func _init() -> void:
	large = true
	touch_columns = 300
	touch_top = 258
	hints = [["ENTER", "A", "Select", ""], ["ESC", "B", "Main menu", "back"]]


func _summary() -> Dictionary:
	var career = game.module("career")
	return career.summary if career else {}


func build() -> void:
	title = "VICTORY" if game.result.get("won", false) else "TRY AGAIN"
	var summary := _summary()
	var event: Dictionary = summary.get("event", {})
	var rows: Array = []
	if summary.get("next_round", false):
		title = "ROUND %d COMPLETE" % summary.cup_round
		rows.append(["next_round", "Next round"])
	elif not event.is_empty():
		if game.result.get("won", false) and event.has("after"):
			rows.append(["after", "Hear them out"])
		var next: String = game.module("career").next_event()
		if not next.is_empty() and next != event.id:
			rows.append(["next_event", "Next: " + Data.find(next).title])
	if not summary.get("next_round", false):
		rows.append(["restart", "Retry"])
	var bill := _repair_price()
	if bill > 0:
		rows.append(["repair", "Repair: " + ui.P.money(bill)])
	rows.append(["career", "Career"] if not event.is_empty() else ["events", "Events"])
	if event.is_empty():
		rows.append(["free", "Free drive"])
	if game.module("replay") and game.module("replay").can_watch(): rows.append(["page:replays", "Watch replay"])
	rows.append(["menu", "Main menu"])
	var top := 648 - rows.size() * 50
	for i in rows.size():
		ui._add(rows[i][0], rows[i][1], top + i * 50, 43, 405)


func _repair_price() -> int:
	var condition = game.module("condition")
	return condition.bill(game.profile.cars[game.profile.active].wear) if condition else 0


func activate(key: String, _direction: int) -> bool:
	var career = game.module("career")
	match key:
		"next_round":
			career.launch(career.active.id)
			return true
		"next_event":
			var next: String = career.next_event()
			game.command("career")
			ui._activate(next)
			return true
		"repair":
			if game.module("condition").repair_owned(game.profile.active):
				game.effects.cue("cash")
				game.toast("Good as new")
			else:
				game.toast("Insufficient credits")
			return true
		"after":
			ui.story(_summary().event.after, func(): pass)
			return true
	return false


func draw() -> void:
	var r: Dictionary = game.result
	var summary := _summary()
	var event: Dictionary = summary.get("event", {})
	var medal := int(summary.get("medal", 0))
	ui._text(ui.bold, event.get("title", Registry.title(game.mode)).to_upper(), 71, 170, 18, ui.tone("ice"), HORIZONTAL_ALIGNMENT_LEFT, 480)
	if medal > 0:
		ui._medal(Vector2(98, 218), 26, medal)
	var x := 142.0 if medal > 0 else 71.0
	ui._text(ui.bold, "%s MEDAL" % Data.MEDALS[medal].to_upper() if medal > 0 else "NO MEDAL", x, 211, 20, ui.medal_tone(medal) if medal else ui.MUTE)
	if r.record:
		ui._text(ui.bold, "NEW PERSONAL BEST", x + 175, 211, 17, ui.tone("ice"))
	ui._text(ui.body, r.detail, x, 238, 18, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 560 - x)
	# The books
	var lines: Array = [["Prize", r.payout]]
	if r.bonus: lines.append(["Career bonus", r.bonus])
	if summary.get("extras", 0): lines.append(["Bonuses", summary.extras])
	var notes: Array = summary.get("notes", []).slice(0, 5)
	var table: Array = summary.get("cup", [])
	var height := 118 + lines.size() * 32 + notes.size() * 27 + (50 + mini(table.size(), 6) * 28 if not table.is_empty() else 0)
	ui._card(Rect2(690, 146, 512, height), "gold" if r.won else "red")
	var y := 184.0
	for line: Array in lines:
		ui._text(ui.body, line[0], 712, y, 19, ui.MUTE)
		ui._right(ui.display, ("+ " if line[1] >= 0 else "- ") + ui.P.money(absi(line[1])), 1180, y, 22, ui.WHITE if line[1] >= 0 else ui.tone("red"), 300)
		y += 32
	ui.draw_line(Vector2(712, y - 12), Vector2(1180, y - 12), Color("718ea64a"), 1)
	y += 18
	var p = game.profile
	var level: int = p.level()
	var base := 250.0 * level * (level - 1)
	ui._text(ui.bold, "DRIVER LEVEL %d" % level, 712, y, 17, ui.WHITE)
	ui._right(ui.bold, "+%d XP%s" % [summary.get("xp", 0), "     +%d REPUTATION" % summary.reputation if summary.get("reputation", 0) else ""], 1180, y, 17, ui.tone("ice"), 300)
	ui._meter(712, y + 12, 464, 9, (p.xp - base) / (500.0 * level), ui.tone("ice"))
	y += 54
	for note: String in notes:
		ui.draw_circle(Vector2(718, y - 6), 3.5, ui.tone("gold"), true, -1.0, true)
		ui._text(ui.body, note, 732, y, 17, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 448)
		y += 27
	if not table.is_empty():
		y += 14
		ui._text(ui.bold, "STANDINGS AFTER ROUND %d" % summary.cup_round, 712, y, 14, ui.MUTE)
		for i in mini(table.size(), 6):
			y += 28
			var mine: bool = table[i][0] == "you"
			if mine: ui._stripe(708, y - 20, 470, 26, Color(ui.tone("selected"), 0.75), 5)
			ui._text(ui.bold, "%d" % (i + 1), 718, y, 17, ui.WHITE)
			ui._text(ui.bold, "You" if mine else Drivers.title(table[i][0]), 752, y, 17, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 300)
			ui._right(ui.display, "%d PTS" % table[i][1], 1168, y, 17, ui.WHITE, 120)
