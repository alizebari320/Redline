extends "res://ui/page.gd"
## Every setting, one tab per category, with a sentence on what it does.

const Settings = preload("res://core/settings.gd")
const ABOUT := {
	"graphics": "Shadows, resolution scale and edge smoothing together. Lower it first if the game stutters.",
	"fps": "Shows how many frames are drawn each second.",
	"fullscreen": "F11 switches at any time.",
	"time": "The light in free drive. Some career events bring their own.",
	"weather": "Rain costs grip and fog costs sight.",
	"traffic": "How many cars share the streets in free drive and city work.",
	"gearbox": "Manual uses the shift keys. The clutch version stalls nothing, but rewards timing.",
	"damage": "Arcade heals by itself. Full keeps its marks until repaired, and repairs cost credits after an event.",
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
	"camera": "C, or Y on a gamepad, changes it while driving.",
	"shake": "Camera movement when the car hits something.",
	"hud_detail": "Essential keeps speed, position and warnings. Full adds tires, temperature and rivals.",
	"hints": "Short tips the first time something new happens.",
	"hud_scale": "Size of everything drawn over the road.",
	"units": "Used on the speedometer and in results.",
	"contrast": "Solid panels and brighter text.",
	"colors": "Replaces the red, cyan and gold accents with colors that stay distinct.",
	"subtitles": "Text for spoken lines from rivals and passengers.",
	"reduced_motion": "No sliding menus, typing text or pulsing instruments.",
	"flashes": "Turn off to replace blinking warnings with steady ones.",
}

var _page := 0


func _init() -> void:
	title = "SETTINGS"
	hints = [["LEFT / RIGHT", "D-PAD", "Adjust", ""], ["Q / E", "LB RB", "Category", ""], ["ESC", "B", "Save and return", "back"]]


func build() -> void:
	ui.tabs(Settings.PAGES.map(func(key): return Settings.PAGE_TITLES[key]), _page)
	var keys := Settings.on_page(Settings.PAGES[_page])
	for i in keys.size():
		ui._add(keys[i], Settings.label(keys[i]), 198 + i * 45, 40, 540, true)
	if Settings.PAGES[_page] == "controls":
		ui._add("page:bindings", "Change controls", 198 + keys.size() * 45, 40, 540)


func tab(step: int) -> bool:
	_page = posmod(_page + step, Settings.PAGES.size())
	return true


func value(key: String) -> String:
	return Settings.text(key, game.profile.settings[key]) if Settings.TABLE.has(key) else ""


func activate(key: String, direction: int) -> bool:
	if key == "category":
		tab(direction)
		ui.focus = 0
		ui._build()
		return true
	return false


func draw() -> void:
	if ui.panel.is_empty():
		return
	var key: String = ui.panel[ui.focus].key
	var text: String = ABOUT.get(key, "Choose a key and a gamepad button for every action." if key == "page:bindings" else "")
	if text.is_empty():
		return
	ui._card(Rect2(690, 198, 512, 128))
	ui._text(ui.bold, ui.panel[ui.focus].title.to_upper(), 712, 228, 16, ui.tone("ice"), HORIZONTAL_ALIGNMENT_LEFT, 460)
	ui._para(ui.body, text, 712, 256, 18, ui.WHITE, 464, 3)
