extends "res://ui/page.gd"
## Arrange the driving buttons with a finger, and set the neutral position for tilt
## steering. The buttons themselves belong to mobile/touch.gd, which draws them on top.

const Settings = preload("res://core/settings.gd")
const Tilt = preload("res://mobile/tilt.gd")
const SIZE_STEP := 0.1
const OPACITY_STEP := 0.25

var tilting := false


func _init() -> void:
	show_level = false
	scenic = false


func opened() -> void:
	_show(false)


func closed() -> void:
	game.module("touch").sensing = false
	game.module("touch").edit(false)


func _show(tilt: bool) -> void:
	tilting = tilt
	game.module("touch").sensing = tilt
	game.module("touch").edit(not tilt)


func build() -> void:
	title = "TILT STEERING" if tilting else "TOUCH BUTTONS"
	hints = [["TAP", "A", "Choose", ""], ["BACK", "B", "Return", "back"]] if tilting else []
	footer = "" if tilting else " " # the buttons are down there
	var rows: Array = [["touch_steering", "Steering", true], ["tilt_range", "Sensitivity", true], ["calibrate", "Straight ahead is here", false],
		["level", "Straight ahead is level", false], ["done", "Done", false]] if tilting else [["button", "Button", true], ["size", "Size", true],
		["opacity", "Opacity", true], ["reset_one", "Put this one back", false], ["reset_all", "Put all back", false], ["tilt", "Calibrate tilt", false], ["done", "Done", false]]
	for i in rows.size():
		var row: Dictionary = ui._add(rows[i][0], rows[i][1], (210 if tilting else 214) + i * (66 if tilting else 55), 58 if tilting else 50, 500 if tilting else 380, rows[i][2])
		if not tilting: row.rect.position.x = 440


func value(key: String) -> String:
	var touch = game.module("touch")
	match key:
		"button": return touch.NAMES[touch.selected]
		"size", "opacity": return "%d%%" % roundi(touch.trait_of(touch.selected, key) * 100.0)
	return Settings.text(key, game.profile.settings[key]) if Settings.TABLE.has(key) else ""


func activate(key: String, direction: int) -> bool:
	var touch = game.module("touch")
	match key:
		"button":
			var names: Array = touch.rects.keys()
			touch.selected = names[posmod(names.find(touch.selected) + direction, names.size())]
			touch.view.queue_redraw()
			return true
		"size": touch.customize(touch.selected, {"size": clampf(snappedf(touch.trait_of(touch.selected, "size") + direction * SIZE_STEP, SIZE_STEP), 0.6, 1.8)})
		"opacity": touch.customize(touch.selected, {"opacity": clampf(snappedf(touch.trait_of(touch.selected, "opacity") + direction * OPACITY_STEP, OPACITY_STEP), 0.25, 1.5)})
		"reset_one": touch.reset_button(touch.selected)
		"reset_all": touch.reset_all()
		"calibrate":
			game.toast("This position now steers straight" if touch.calibrate() else "No motion sensor on this device")
		"level":
			touch.calibrate(true)
			game.toast("Holding the device level steers straight")
		"tilt", "done":
			if key == "done" and not tilting:
				game.command("back")
				return true
			_show(key == "tilt")
			ui.focus = 0
			ui._build()
			return true
		_:
			if Settings.TABLE.has(key):
				game.change_setting(key, direction)
				return true
			return false
	game._save()
	return true


func back() -> bool:
	if not tilting:
		return false
	_show(false)
	ui._build()
	return true


func draw() -> void:
	var touch = game.module("touch")
	if not tilting:
		ui._text(ui.body, "Drag a button to move it.", 440, 190, 20, ui.MUTE, HORIZONTAL_ALIGNMENT_CENTER, 380)
		return
	var middle := Vector2(910, 370)
	ui._card(Rect2(640, 198, 540, 390))
	if not touch.tilt.working:
		ui._para(ui.body, "This device reports no motion sensor. The steering buttons are used instead.", 680, 350, 22, ui.WHITE, 460, 4)
		return
	var turned: float = touch.tilt.angle - touch.neutral()
	var amount: float = Tilt.steer(touch.tilt.angle, touch.neutral(), game.profile.settings.tilt_range)
	var way := Vector2.from_angle(deg_to_rad(turned))
	ui.draw_arc(middle, 104, 0, TAU, 64, ui.MUTE, 3.0, true)
	ui.draw_arc(middle, 92, 0, TAU, 64, ui.WHITE, 14.0, true)
	ui.draw_line(middle - way * 88, middle + way * 88, ui.WHITE, 14.0, true)
	ui.draw_line(middle, middle + way.orthogonal() * -88, ui.WHITE, 14.0, true)
	ui.draw_circle(middle, 24, ui.tone("red"), true, -1.0, true)
	ui.draw_rect(Rect2(700, 510, 420, 10), Color(ui.WHITE, 0.2))
	ui.draw_rect(Rect2(910 + minf(0.0, amount) * 210, 510, absf(amount) * 210, 10), ui.tone("ice"))
	ui.draw_rect(Rect2(908, 503, 4, 24), ui.WHITE)
	ui._text(ui.bold, "%d°     STEERING %d%%" % [roundi(turned), roundi(amount * 100.0)], 700, 560, 18, ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 420)
