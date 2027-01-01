extends "res://ui/page.gd"
## Every setting, one tab per category, with a sentence on what it does.

const Settings = preload("res://core/settings.gd")
const ABOUT := {
	"language": "Choose the language for menus and driving instructions.",
	"graphics": "Shadows, resolution scale and edge smoothing together. Lower it first if the game stutters.",
	"fps": "Shows how many frames are drawn each second.",
	"fullscreen": "F11 switches at any time.",
	"time": "The light in free drive. Some career events bring their own.",
	"weather": "Rain costs grip and fog costs sight.",
	"traffic": "How many cars share the streets in free drive and city work.",
	"gearbox": "Manual uses the shift keys. The clutch version stalls nothing, but rewards timing.",
	"damage": "Arcade heals by itself. Full keeps damage between drives. Use Repair to fix it instantly.",
	"fuel": "The tank empties while you drive. Endurance races always use fuel.",
	"abs": "Keeps the wheels turning under hard braking, so the car still steers.",
	"traction": "Trims the throttle when the driven wheels spin.",
	"stability": "Brakes single wheels to catch a slide early. Turn it off for long drifts.",
	"countersteer": "Helps the steering into a slide.",
	"difficulty": "How quickly opponents corner and brake. They never get extra grip or power.",
	"steering": "How fast the wheels follow the keys or stick.",
	"deadzone": "Raise it if the car pulls to one side with the stick released.",
	"vibration": "Rumble on kerbs, gear changes and contact.",
	"sound": "Everything together.",
	"engine_volume": "Engine, exhaust, turbo and gear changes.",
	"effects_volume": "Tires, impacts and surfaces.",
	"ambient_volume": "Wind, rain, thunder, sea and city.",
	"music_volume": "The car radio.",
	"ui_volume": "Menu clicks and event signals.",
	"voice_volume": "Radio voices and navigation.",
	"radio": "Station to start with. The radio key changes it while driving.",
	"shadows": "Off is fastest. Cars only keeps the car on the road; higher levels are sharper and reach further.",
	"reflections": "Wet roads mirror lamps cheaply. Screen space costs more and also shows cars and buildings.",
	"occlusion": "Soft shading in corners and under cars.",
	"antialias": "Smooths edges. MSAA keeps the picture sharp, Temporal is smoothest but softer in motion.",
	"scale": "Draws the 3D picture smaller or larger than the screen. The strongest setting for speed.",
	"distance": "How far away buildings, trees and lamps are drawn.",
	"volumetric": "Light beams in fog and rain. Needs a strong graphics card.",
	"particles": "How many particles smoke, spray, rain and sparks use.",
	"detail": "Texture layers on roads and walls, and rooms behind windows.",
	"look": "How far and how fast the view turns when you look around.",
	"bloom": "Glow around lamps, neon and the sun.",
	"resolution": "Size of the window. Fullscreen always uses the size of the screen.",
	"vsync": "Prevents torn pictures. Off reacts fastest, Mailbox avoids tearing without waiting.",
	"dynamic": "Lowers the 3D picture while driving when the frame rate drops, and restores it when there is time to spare. If that is not enough, it holds a steady 30.",
	"pedestrians": "How many people are on the pavements. Fewer come out at night and in rain.",
	"gps_route": "Fastest prefers highways and open roads. Shortest saves distance.",
	"guidance": "Two notes before each turn on a map route: rising for right, falling for left. Text needs subtitles on.",
	"frame_limit": "60 feels smoothest. 30 is steadier on slow devices and saves power and heat.",
	"motion_blur": "Blurs the edges of the view at high speed.",
	"brightness": "Set it so the darkest street corner is just visible.",
	"renderer": "Compatibility runs on older graphics cards with fewer effects. Takes effect after a restart.",
	"day_length": "Real time for a full day when the time of day is set to Day cycle.",
	"police": "How closely patrols watch the streets in free drive.",
	"camera_distance": "How far the chase camera follows behind.",
	"fov": "A wider view shows more and feels faster.",
	"seat": "How high the driver sits in the cockpit view.",
	"speed_effect": "Widens the view as you go faster.",
	"mirrors": "Smooth updates the mirrors more often and costs some speed.",
	"camera": "C, or Y on a gamepad, changes it while driving.",
	"shake": "Camera movement when the car hits something. Reduced keeps a hint of it.",
	"hud_detail": "Essential keeps speed, position and warnings. Full adds tires, temperature and rivals.",
	"hints": "Short tips the first time something new happens.",
	"hud_scale": "Size of everything drawn over the road.",
	"units": "Used on the speedometer and in results.",
	"contrast": "Solid panels and brighter text.",
	"colors": "Replaces the red, cyan and gold accents with colors that stay distinct.",
	"subtitles": "Text for spoken lines from rivals and passengers.",
	"reduced_motion": "No sliding menus, typing text or pulsing instruments.",
	"touch_controls": "Automatic shows the driving buttons on phones and tablets and hides them when a gamepad is used.",
	"touch_steering": "Buttons steer left and right with the thumb. Tilt steers by turning the whole phone.",
	"tilt_range": "Direct reaches full lock with a small turn of the phone, Gentle needs a large one.",
	"touch_gas": "Automatic drives by itself, so only braking and steering are left to do.",
	"touch_size": "Size of all driving buttons. Each one can also be changed in the button editor.",
	"touch_opacity": "How clearly the driving buttons stand out from the road.",
	"haptics": "A short buzz for button presses, contact and gear changes.",
	"battery": "Fewer frames and simpler effects for longer drives. Automatic starts when the battery runs low or the device gets hot.",
	"trial": "Drives a fixed route for a minute and a half and measures every picture. The report stays on this device until you share it.",
	"text_size": "Larger words in menus, captions and tips, where there is room for them.",
	"holding": "Tap once to keep nitro or the accelerator on, and again to let go. The brake always ends it.",
	"touch_side": "Right swaps the two halves: steering for the right thumb, pedals for the left. Buttons you moved yourself stay.",
	"flashes": "Turn off to replace blinking warnings with steady ones.",
}

## Said differently while playing by touch.
const TOUCH_ABOUT := {
	"gearbox": "Manual adds buttons to shift with. The clutch version stalls nothing, but rewards timing.",
	"steering": "How fast the wheels follow the buttons or stick.",
	"radio": "Station to start with. The radio button changes it while driving.",
	"camera": "The camera button changes it while driving.",
	"scale": "Draws the 3D picture smaller than the screen. The strongest setting for speed and battery.",
	"volumetric": "Light beams in fog and rain. Too heavy for most phones.",
}
## Windows and graphics drivers, which a phone does not have.
const DESKTOP_ONLY := ["fullscreen", "resolution", "renderer", "vsync"]
## Rows that open something else.
const LINKS := {"page:bindings": "Change controls", "page:touch_layout": "Edit touch buttons", "calibrate": "Calibrate tilt", "trial": "Performance test"}
const Pages = preload("res://ui/pages.gd")
const Buses = preload("res://core/audio_buses.gd")
const RESET := Rect2(690, 592, 512, 52)
const TRACK_X := 891.0
const TRACK_WIDTH := 231.0
const SLIDER_STEP := 46.0

var _page := 0
var _volume_keys := ["sound"] + Buses.BUSES.values()
var _pressed := ""
var _choice := -1
var _preview := -1
var _start := Vector2.ZERO


func _init() -> void:
	title = "SETTINGS"
	hints = [["LEFT / RIGHT", "D-PAD", "Adjust", ""], ["Q / E", "LB RB", "Category", ""], ["ESC", "B", "Save and return", "back"]]


func build() -> void:
	var pages := shown()
	_page = mini(_page, pages.size() - 1)
	ui.tabs(pages.map(func(key): return Settings.PAGE_TITLES[key]), _page)
	var name: String = pages[_page]
	var keys: Array = Settings.on_page(name)
	if name == "quick": keys = Settings.ESSENTIALS_TOUCH if "touch" in pages else Settings.ESSENTIALS
	if ui.phone: keys = keys.filter(func(key): return key not in DESKTOP_ONLY)
	if name == "controls": keys.append("page:bindings")
	if name == "touch" and Pages.TABLE.has("touch_layout"): keys.append_array(["page:touch_layout", "calibrate"])
	if name == "display": keys.append("trial")
	var step := mini(45, 452 / keys.size())
	for i in keys.size():
		ui._add(keys[i], LINKS[keys[i]] if LINKS.has(keys[i]) else Settings.label(keys[i]), 198 + i * step, step - 5, 540, not LINKS.has(keys[i]))


## The touch page exists on phones, and on a computer that is used by touch.
func shown() -> Array:
	return ["quick"] + Settings.PAGES.filter(func(key): return key != "touch" or ui.phone or ui.touch or game.profile.settings.touch_controls == 1)


func tab(step: int) -> bool:
	let_go()
	_page = posmod(_page + step, shown().size())
	return true


func value(key: String) -> String:
	if key == _pressed and _preview >= 0: return Settings.text(key, _preview)
	return Settings.text(key, game.profile.settings[key]) if Settings.TABLE.has(key) else ""


func activate(key: String, direction: int) -> bool:
	if key == "category":
		tab(direction)
		ui.focus = 0
		ui._build()
		return true
	if key == "calibrate":
		game.command("page:touch_layout")
		ui._activate("tilt")
		return true
	if key == "trial":
		var begin := func(): game.module("trial").begin()
		if ui.root_page == "pause": ui.confirm("Performance test", "This ends the current drive.", "START", begin)
		else: begin.call()
		return true
	return false


func _button(i: int) -> Rect2:
	return Rect2(690 + (i % 2) * 261, 331 + (i / 2) * 51, 251, 45)


func _slider(i: int) -> Rect2:
	return Rect2(690, 263 + i * SLIDER_STEP, 512, SLIDER_STEP - 1)


func _within_drag(at: Vector2) -> bool:
	# Allow dragging past either end of a slider, but cancel a swipe down the mixer.
	if _preview >= 0: return absf(at.y - _start.y) <= SLIDER_STEP
	return at.distance_to(_start) <= ui.SLACK


func _level(x: float) -> void:
	var n := roundi(clampf((x - TRACK_X) / TRACK_WIDTH, 0.0, 1.0) * Settings.limit(_pressed))
	if n == _preview: return
	_preview = n
	var mix: Dictionary = game.profile.settings.duplicate()
	mix[_pressed] = n
	Buses.apply(mix)
	ui.queue_redraw()


func let_go() -> void:
	if _preview >= 0: Buses.apply(game.profile.settings)
	_preview = -1
	_pressed = ""
	_choice = -1


func closed() -> void: let_go()


func input(event: InputEvent) -> bool:
	if not event is InputEventMouse or ui.panel.is_empty(): return false
	var at: Vector2 = ui.spot(event.position)
	var key: String = ui.panel[ui.focus].key
	if event is InputEventMouseMotion:
		if _pressed.is_empty(): return false
		if not event.button_mask & MOUSE_BUTTON_MASK_LEFT or key != _pressed or not _within_drag(at): let_go()
		elif _preview >= 0: _level(at.x)
		return true
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT: return false
	if event.pressed:
		if not _pressed.is_empty(): let_go()
		if not Settings.TABLE.has(key): return false
		_start = at
		if RESET.has_point(at):
			_pressed = key
		elif key in _volume_keys:
			for i in _volume_keys.size():
				if not _slider(i).has_point(at): continue
				_pressed = _volume_keys[i]
				ui._fling = 0.0
				ui._move(ui.panel.find_custom(func(row): return row.key == _pressed))
				ui._reveal()
				if at.x >= TRACK_X - 16: _level(at.x)
				else: _pressed = ""
				return true
		else:
			for i in Settings.limit(key) + 1:
				if _button(i).has_point(at):
					_pressed = key
					_choice = i
					break
		return not _pressed.is_empty()
	if _pressed.is_empty(): return false
	var target := -1
	if key == _pressed and not event.is_canceled() and _within_drag(at):
		if _preview >= 0:
			_level(at.x)
			target = _preview
		elif _choice >= 0 and _button(_choice).has_point(at): target = _choice
		elif _choice < 0 and RESET.has_point(at): target = Settings.TABLE[key][2]
	let_go()
	if target >= 0 and target != ui.option(key):
		game.change_setting(key, target - ui.option(key))
		ui._refresh_page()
		game.effects.cue("tick")
	ui.queue_redraw()
	return true


func _mixer(key: String) -> void:
	for i in _volume_keys.size():
		var bus: String = _volume_keys[i]
		var level: int = _preview if bus == _pressed and _preview >= 0 else ui.option(bus)
		var area := _slider(i)
		var y := area.get_center().y
		var ink: Color = ui.tone("ice") if bus == key else ui.WHITE
		ui.draw_rect(area, Color("203a4f") if bus == key else Color("0b182af5"))
		ui._text(ui.bold, Settings.label(bus), 706, y + 6, 16, ink, HORIZONTAL_ALIGNMENT_LEFT, 166)
		var width := TRACK_WIDTH * level / Settings.limit(bus)
		ui.draw_rect(Rect2(TRACK_X, y - 3, TRACK_WIDTH, 6), Color("46566b"))
		ui.draw_rect(Rect2(TRACK_X, y - 3, width, 6), ui.tone("ice"))
		ui.draw_circle(Vector2(TRACK_X + width, y), 9, ink, true, -1, true)
		ui._right(ui.bold, Settings.text(bus, level), 1188, y + 6, 17, ink, 52)


func draw() -> void:
	if ui.panel.is_empty():
		return
	var key: String = ui.panel[ui.focus].key
	var text: String = ABOUT.get(key, {"page:bindings": "Choose a key and a gamepad button for every action.", "page:touch_layout": "Move and resize every driving button.",
		"calibrate": "Hold the phone the way you like to drive and make that the middle."}.get(key, ""))
	if ui.touch: text = TOUCH_ABOUT.get(key, text)
	if text.is_empty():
		return
	var mixer := key in _volume_keys
	ui._card(Rect2(690, 198, 512, 63 if mixer else 124))
	ui._text(ui.bold, ui.panel[ui.focus].title.to_upper(), 712, 222, 16, ui.tone("ice"), HORIZONTAL_ALIGNMENT_LEFT, 460)
	ui._para(ui.body, text, 712, 248, 18, ui.WHITE, 464, 3)
	if not Settings.TABLE.has(key): return
	if mixer:
		_mixer(key)
	else:
		for i in Settings.limit(key) + 1:
			var rect := _button(i)
			var active: bool = i == ui.option(key)
			ui.draw_rect(rect, Color("204555") if active else Color("0b182af5"))
			if active: ui.draw_rect(rect.grow(-1), ui.tone("ice"), false, 2.0)
			ui._text(ui.bold, Settings.text(key, i), rect.position.x + 10, rect.get_center().y + 6, 18, ui.tone("ice") if active else ui.WHITE, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 20)
	ui.draw_rect(RESET, Color("101c30f5"))
	ui._text(ui.bold, "Reset " + Settings.label(key).to_lower(), 708, 625, 17, ui.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 275)
	ui._right(ui.bold, Settings.text(key, Settings.TABLE[key][2]), 1184, 625, 17, ui.tone("gold"), 190)
