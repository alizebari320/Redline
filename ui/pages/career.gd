extends "res://ui/page.gd"
## Career: one tab per chapter, its events, its host and what each event pays.

const Data = preload("res://missions/career_data.gd")
const Registry = preload("res://missions/registry.gd")
const Routes = preload("res://missions/routes.gd")
const Drivers = preload("res://missions/drivers.gd")
const Portrait = preload("res://ui/portrait.gd")
const Settings = preload("res://core/settings.gd")

var _chapter := 0


func _init() -> void:
	title = "CAREER"
	hints = [["ENTER", "A", "Start", "choose"], ["Q / E", "LB RB", "Chapter", ""], ["X", "X", "Hear the story", "story"], ["ESC", "B", "Back", "back"]]


func _career():
	return game.module("career")


func opened() -> void:
	# Start where the driver left off.
	var next: String = _career().next_event()
	_chapter = maxi(0, Data.chapter_of(next)) if not next.is_empty() else Data.CHAPTERS.size() - 1
	_focus_next.call_deferred()


func _focus_next() -> void:
	var next: String = _career().next_event()
	for i in ui.panel.size():
		if ui.panel[i].key == next:
			ui.focus = i
	ui._reveal()


func build() -> void:
	ui._list = Vector2.ZERO
	var career = _career()
	ui.begin_list(240, 646)
	var events: Array = Data.CHAPTERS[_chapter].events
	for i in events.size():
		var event: Dictionary = events[i]
		var lock: String = career.event_lock(event.id)
		var kind := "Championship cup" if event.mode == "cup" else Registry.title(event.mode)
		var row: Dictionary = ui._add(event.id, event.title, 240 + i * 58, 52, 560, false, lock if not lock.is_empty() else ("Finale   /   " if event.get("boss", false) else "") + kind)
		row.medal = career.medal_of(event.id)
		row.locked = not lock.is_empty()
	ui.end_list()


func tab(step: int) -> bool:
	_chapter = posmod(_chapter + step, Data.CHAPTERS.size())
	return true


func extra(button: String) -> void:
	if button == "X":
		_tell(func(): pass)


func _tell(done: Callable) -> void:
	ui.story(Data.CHAPTERS[_chapter].intro, done)


func previews(key: String) -> bool: return key != "story"


func activate(key: String, _direction: int) -> bool:
	if key == "story":
		_tell(func(): pass)
		return true
	var event := Data.find(key)
	if event.is_empty():
		return false
	var lock: String = _career().event_lock(key)
	if not lock.is_empty():
		game.toast(lock)
		return true
	var seen: Dictionary = _career().book()
	var lines: Array = []
	if not seen.has("met_" + Data.CHAPTERS[_chapter].id):
		seen["met_" + Data.CHAPTERS[_chapter].id] = true
		lines.append_array(Data.CHAPTERS[_chapter].intro)
	if _career().medal_of(key) == 0:
		lines.append_array(event.get("talk", []))
	ui.story(lines, func(): _career().launch(key))
	return true


func input(event: InputEvent) -> bool:
	# The chapter strip answers clicks like tabs do.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var at: Vector2 = (event.position - ui.inset) / ui.unit
		for i in Data.CHAPTERS.size():
			if Rect2(_lamp(i).x - 66, 142, 132, 84).has_point(at) and i != _chapter:
				ui._tab(i - _chapter)
				return true
	return false


func _lamp(i: int) -> Vector2:
	return Vector2(140 + i * 141.6, 170)


func draw() -> void:
	var career = _career()
	# The bridge: one lamp per chapter, lit when it is finished.
	ui.draw_rect(Rect2(70, 142, 1132, 84), Color("081223b8"))
	ui.draw_line(Vector2(70, 170), Vector2(1202, 170), Color("50688a"), 3)
	for i in Data.CHAPTERS.size():
		var at := _lamp(i)
		var lit: bool = career.complete(i)
		var open: bool = career.chapter_lock(i).is_empty()
		if i == _chapter:
			ui.draw_circle(at, 25, ui.tone("selected"), true, -1.0, true)
		ui.draw_circle(at, 20, Color("0b182a"), true, -1.0, true)
		ui.draw_circle(at, 15, ui.tone("gold") if lit else (Color("38506f") if open else Color("1c2b40")), true, -1.0, true)
		if lit:
			ui.draw_arc(at, 20, 0, TAU, 32, Color(ui.tone("gold"), 0.5), 3.0, true)
		elif not open:
			ui._lock(at - Vector2(0, 3), ui.MUTE)
		else:
			ui._text(ui.bold, str(i + 1), at.x - 15, at.y + 6, 16, ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 30)
		ui._text(ui.bold, Data.CHAPTERS[i].title.to_upper(), at.x - 70, at.y + 47, 13, ui.WHITE if i == _chapter else ui.MUTE, HORIZONTAL_ALIGNMENT_CENTER, 140)
	var data: Dictionary = Data.CHAPTERS[_chapter]
	ui._card(Rect2(690, 240, 512, 406), "gold" if career.complete(_chapter) else "ice")
	Portrait.draw(ui, data.host, Rect2(1074, 254, 112, 128))
	ui._text(ui.bold, "CHAPTER %d   /   %s" % [_chapter + 1, data.place.to_upper()], 712, 270, 14, ui.MUTE, HORIZONTAL_ALIGNMENT_LEFT, 340)
	ui._text(ui.condensed, data.title.to_upper(), 711, 306, 32, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 340)
	ui._text(ui.bold, "WITH %s   /   %d OF %d EVENTS" % [data.crew.to_upper(), career.finished_in(_chapter), data.events.size()], 712, 332, 14, ui.tone("ice"), HORIZONTAL_ALIGNMENT_LEFT, 340)
	var lock: String = career.chapter_lock(_chapter)
	ui._text(ui.body, lock if not lock.is_empty() else "%d reputation   /   %d of %d career events" % [game.profile.reputation, career.total_done(), Data.count()], 712, 360, 16, ui.tone("gold") if not lock.is_empty() else ui.MUTE, HORIZONTAL_ALIGNMENT_LEFT, 345)
	ui.draw_line(Vector2(712, 396), Vector2(1180, 396), Color("718ea64a"), 1)
	if ui.focus >= ui.panel.size():
		return
	var event := Data.find(ui.panel[ui.focus].key)
	if event.is_empty():
		return
	ui._text(ui.condensed, event.title.to_upper(), 711, 432, 30, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 460)
	var y: float = ui._para(ui.body, event.brief, 712, 462, 18, ui.WHITE, 464, 2)
	var facts: Array[String] = []
	if event.mode == "cup":
		facts.append("%d rounds" % event.rounds.size())
	var options: Dictionary = event.get("options", {})
	if options.has("route"): facts.append(Routes.title(options.route))
	if options.has("laps"): facts.append("%d laps" % options.laps)
	if event.has("time"): facts.append(Settings.text("time", event.time))
	if event.has("weather"): facts.append(Settings.text("weather", event.weather))
	if not facts.is_empty():
		ui._text(ui.bold, "   /   ".join(facts), 712, y + 4, 15, ui.tone("ice"), HORIZONTAL_ALIGNMENT_LEFT, 464)
		y += 25
	var names: Array = options.get("rivals", event.get("field", []))
	if not names.is_empty():
		ui._text(ui.bold, "AGAINST   " + ", ".join(names.map(func(id): return Drivers.title(id))), 712, y + 4, 15, ui.MUTE, HORIZONTAL_ALIGNMENT_LEFT, 464)
		y += 25
	var need: String = career.needs_text(event)
	if not need.is_empty():
		ui._text(ui.bold, "ALSO   " + need, 712, y + 4, 15, ui.tone("gold"), HORIZONTAL_ALIGNMENT_LEFT, 464)
	ui._text(ui.bold, "PRIZE", 712, 602, 14, ui.MUTE)
	var bonus := ""
	if _chapter == 0:
		bonus = "   +%s" % ui.P.money(12500 if event.id == "coast5" else 3500) if career.medal_of(event.id) == 0 else ""
	ui._text(ui.display, ui.P.money(career.payout_of(event)) + bonus, 711, 631, 24, ui.tone("ice"), HORIZONTAL_ALIGNMENT_LEFT, 300)
	var medal: int = career.medal_of(event.id)
	ui._right(ui.bold, Data.MEDALS[medal].to_upper() if medal else "NOT WON YET", 1180, 631, 17, ui.medal_tone(medal) if medal else ui.MUTE, 150)
