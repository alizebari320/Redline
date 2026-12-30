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
	"damage": "Arcade heals by itself. Full keeps its marks until repaired, and a garage charges for repairs.",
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
	"dynamic": "Lowers the 3D picture while driving when the frame rate drops, and restores it when there is time to spare.",
	"pedestrians": "How many people are on the pavements. Fewer come out at night and in rain.",
	"gps_route": "Fastest prefers highways and open roads. Shortest saves distance.",
	"guidance": "Two notes before each turn on a map route: rising for right, falling for left. Text needs subtitles on.",
	"frame_limit": "A steady lower rate saves power and noise.",
	"motion_blur": "Blurs the edges of the view at high speed.",
	"brightness": "Set it so the darkest street corner is just visible.",
	"renderer": "Compatibility runs on older graphics cards with fewer effects. Takes effect after a restart.",
	"day_length": "Real time for a full day when the time of day is set to Day cycle.",
	"police": "How closely patrols watch the streets in free drive.",
	"camera_distance": "How far the chase camera follows behind.",
	"fov": "A wider view shows more and feels faster.",
	"speed_effect": "Widens the view as you go faster.",
	"mirrors": "Smooth updates the mirrors more often and costs some speed.",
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
	"touch_controls": "Automatic shows the driving buttons on phones and tablets and hides them when a gamepad is used.",
	"touch_steering": "Buttons steer left and right with the thumb. Tilt steers by turning the whole phone.",
	"tilt_range": "Direct reaches full lock with a small turn of the phone, Gentle needs a large one.",
	"touch_gas": "Automatic drives by itself, so only braking and steering are left to do.",
	"touch_size": "Size of all driving buttons. Each one can also be changed in the button editor.",
	"touch_opacity": "How clearly the driving buttons stand out from the road.",
	"haptics": "A short buzz for button presses, contact and gear changes.",
	"battery": "Fewer frames and simpler effects for longer drives. Automatic starts when the battery runs low.",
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
