extends "res://ui/page.gd"
## Watch the last drive again, or open and delete saved replays.

const PER_PAGE := 7

var list: Array[Dictionary] = []
var first := 0
var doomed := ""


func _init() -> void:
	title = "REPLAYS"
	footer = "ENTER    Watch          /          DELETE    Remove a saved replay          /          ESC    Back"


func opened() -> void:
	list = game.module("replay").saved()
	doomed = ""
	first = clampi(first, 0, maxi(0, (list.size() - 1) / PER_PAGE * PER_PAGE))


func build() -> void:
	var replay = game.module("replay")
	ui._add("last", "Last drive", 146, 48, 560)
	if not replay.can_watch():
		ui.panel[-1].title = "Last drive: nothing recorded yet"
	for i in range(first, mini(first + PER_PAGE, list.size())):
		var entry := list[i]
		var name: String = replay.title(entry.meta) if entry.error.is_empty() else entry.error
		ui._add("file%d" % i, "Delete this replay?" if entry.file == doomed else name, 206 + (i - first) * 44, 39, 560)
	if list.size() > PER_PAGE:
		ui._add("more", "Page %d of %d" % [first / PER_PAGE + 1, ceili(list.size() / float(PER_PAGE))], 520, 39, 560, true)
	ui._add("back", "Back", 585, 43, 560)


func value(key: String) -> String:
	if key == "last":
		var clip = game.module("replay").clip
		return _clock(clip.length()) if clip.frames > 20 else ""
	if key.begins_with("file"):
		var entry := list[int(key.substr(4))]
		if entry.file == doomed:
			return "Delete again"
		return "%s    %s" % [str(entry.meta.get("date", "")).left(16), _clock(entry.seconds)]
	return ""


static func _clock(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


func draw() -> void:
	if list.is_empty():
		ui._text(ui.body, "Tap Save while watching to keep a replay here." if ui.touch else "Press Enter while watching to save a replay here.", 72, 236, 19, ui.MUTE)


func _file() -> String:
	return ui.panel[ui.focus].key if ui.focus < ui.panel.size() and ui.panel[ui.focus].key.begins_with("file") else ""


func previews(key: String) -> bool: return key.begins_with("file")


func touch_buttons() -> Array:
	return super() + ([["Watch", "choose"], ["Delete", "delete"]] if _file() else [])


func activate(key: String, direction: int) -> bool:
	var replay = game.module("replay")
	if key == "last":
		if not replay.can_watch() or not replay.watch():
			game.toast("Drive first, then watch it here")
		return true
	if key == "delete":
		if _file():
			var entry := list[int(_file().substr(4))]
			ui.confirm("Delete this replay?", "%s. This cannot be undone." % (replay.title(entry.meta) if entry.error.is_empty() else entry.error), "Delete", func():
				replay.remove(entry.file)
				opened()
				ui._refresh_page())
		return true
	if key == "more":
		first = posmod(first / PER_PAGE + direction, ceili(list.size() / float(PER_PAGE))) * PER_PAGE
		return true
	if key.begins_with("file"):
		var entry := list[int(key.substr(4))]
		doomed = ""
		var clip: Variant = replay.fetch(entry.file)
		if clip is String:
			game.toast(clip)
		else:
			replay.watch(clip, entry.file)
		return true
	return false


func input(event: InputEvent) -> bool:
	var remove: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_DELETE \
		or event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_X
	if not remove or ui.focus >= ui.panel.size() or not ui.panel[ui.focus].key.begins_with("file"):
		return false
	var entry := list[int(ui.panel[ui.focus].key.substr(4))]
	if doomed != entry.file:
		doomed = entry.file
	else:
		game.module("replay").remove(entry.file)
		opened()
	ui._refresh_page()
	return true
