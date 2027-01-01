extends RefCounted
## Registry of every player setting. Values are stored as small integers: an
## index into "values", or a number of "step" units. Append entries freely;
## never change the meaning of an existing index, because saves store it.

const PAGES := ["graphics", "display", "world", "driving", "controls", "audio", "camera", "accessibility", "touch"]
## What most people look for, gathered on the first tab. The same settings stay in their
## own categories.
const ESSENTIALS := ["language", "graphics", "frame_limit", "camera", "units", "text_size", "sound", "gearbox"]
const ESSENTIALS_TOUCH := ["language", "graphics", "frame_limit", "touch_steering", "touch_size", "touch_opacity", "page:touch_layout", "sound", "units", "text_size"]
const PAGE_TITLES := {"quick": "Essentials", "graphics": "Graphics", "display": "Display", "world": "World", "driving": "Driving", "controls": "Input",
	"audio": "Audio", "camera": "Camera and HUD", "accessibility": "Accessibility", "touch": "Touch"}
const ONOFF := ["Off", "On"]
const QUALITY := ["Low", "Medium", "High", "Ultra"]

## key: [page, label, default, values, or maximum with a percentage step]
const TABLE := {
	"graphics": ["graphics", "Quality preset", 1, QUALITY],
	"time": ["world", "Time of day", 0, ["Sunset", "Day", "Midnight", "Dawn", "Day cycle", "Morning", "Afternoon", "Golden hour", "Blue hour"]],
	"weather": ["world", "Weather", 0, ["Clear", "Rain", "Fog", "Partly cloudy", "Overcast", "Light rain", "Heavy rain", "Thunderstorm", "Changing"]],
	"traffic": ["world", "Traffic", 2, ["Off", "Light", "Normal", "Busy"]],
	"pedestrians": ["world", "Pedestrians", 2, ["Off", "Few", "Normal", "Many"]],
	"camera": ["camera", "Camera view", 0, ["Chase", "Cockpit", "Hood", "Bumper", "Far chase", "Roof", "Cinematic"]],
	"steering": ["controls", "Steering response", 2, ["Gentle", "Soft", "Standard", "Quick", "Direct"]],
	"sound": ["audio", "Master volume", 7, 10],
	"shake": ["camera", "Impact shake", 1, ["Off", "On", "Reduced"]],
	"fps": ["camera", "FPS counter", 0, ONOFF],
	"fullscreen": ["display", "Window mode", 0, ["Windowed", "Borderless", "Exclusive fullscreen"]],
	# Version 2
	"gearbox": ["driving", "Transmission", 0, ["Automatic", "Manual", "Manual + clutch"]],
	"damage": ["driving", "Damage", 1, ["Off", "Arcade", "Full"]],
	"fuel": ["driving", "Fuel use", 0, ONOFF],
	"abs": ["driving", "Anti-lock brakes", 1, ONOFF],
	"traction": ["driving", "Traction control", 1, ONOFF],
	"stability": ["driving", "Stability control", 1, ONOFF],
	"countersteer": ["driving", "Steering assist", 1, ONOFF],
	"deadzone": ["controls", "Stick dead zone", 2, ["5%", "9%", "13%", "18%", "25%"]],
	"vibration": ["controls", "Controller vibration", 1, ONOFF],
	"engine_volume": ["audio", "Engine", 8, 10],
	"effects_volume": ["audio", "Tires and impacts", 8, 10],
	"ambient_volume": ["audio", "Environment", 7, 10],
	"music_volume": ["audio", "Music", 5, 10],
	"ui_volume": ["audio", "Interface", 7, 10],
	"hud_scale": ["accessibility", "Instrument size", 1, ["90%", "100%", "115%", "130%"]],
	"units": ["driving", "Speed units", 0, ["km/h", "mph"]],
	"camera_distance": ["camera", "Chase distance", 1, ["Close", "Normal", "Far"]],
	"fov": ["camera", "Field of view", 1, ["Narrow", "Normal", "Wide", "Very wide"]],
	"speed_effect": ["camera", "Speed effect", 1, ONOFF],
	"mirrors": ["camera", "Cockpit mirrors", 1, ["Off", "Normal", "Smooth"]],
	"police": ["world", "Police", 2, ["Off", "Relaxed", "Standard", "Strict"]],
	"voice_volume": ["audio", "Radio and navigation", 7, 10],
	"difficulty": ["driving", "Opponents", 1, ["Beginner", "Normal", "Hard", "Expert"]],
	"gps_route": ["world", "GPS route", 0, ["Fastest", "Shortest"]],
	"guidance": ["audio", "Route guidance", 2, ["Off", "Tones", "Tones and text"]],
	"radio": ["audio", "Car radio", 1, ["Off", "Neon Tide", "Harbor Dub", "Alpha Radio", "Late Glass"]],
	"hud_detail": ["camera", "Instruments", 1, ["Essential", "Standard", "Full"]],
	"hints": ["controls", "Driving tips", 1, ONOFF],
	"contrast": ["accessibility", "High contrast", 0, ONOFF],
	"colors": ["accessibility", "Color palette", 0, ["Standard", "Red-green safe", "Blue-yellow safe"]],
	"subtitles": ["accessibility", "Subtitles", 1, ONOFF],
	"reduced_motion": ["accessibility", "Reduced motion", 0, ONOFF],
	# Graphics overrides. 0 follows the preset; see rendering/quality.gd for the levels.
	"shadows": ["graphics", "Shadows", 0, ["Preset", "Off", "Cars only", "Medium", "High", "Ultra"]],
	"reflections": ["graphics", "Reflections", 0, ["Preset", "Sky only", "Wet roads", "Screen space", "Screen space + probe"]],
	"occlusion": ["graphics", "Ambient occlusion", 0, ["Preset", "Off", "Low", "High", "High + bounce light"]],
	"antialias": ["graphics", "Anti-aliasing", 0, ["Preset", "Off", "FXAA", "SMAA", "MSAA 2x", "MSAA 4x", "MSAA 4x + SMAA", "Temporal"]],
	"scale": ["display", "Render scale", 0, ["Preset", "50%", "67%", "80%", "90%", "100%", "125%"]],
	"distance": ["graphics", "Draw distance", 0, ["Preset", "Near", "Medium", "Far", "Full"]],
	"volumetric": ["graphics", "Volumetric fog", 0, ["Preset", "Off", "On", "High"]],
	"bloom": ["graphics", "Bloom", 0, ["Preset", "Off", "Subtle", "Strong"]],
	"resolution": ["display", "Window size", 0, ["Keep", "1280 x 720", "1600 x 900", "1920 x 1080", "2560 x 1440", "3840 x 2160", "1366 x 768", "1920 x 1200", "2560 x 1080", "3440 x 1440"]],
	"vsync": ["display", "V-Sync", 1, ["Off", "On", "Adaptive", "Mailbox"]],
	"frame_limit": ["display", "Frame limit", 0, ["None", "30", "60", "75", "90", "120", "144", "165", "240"]],
	"dynamic": ["display", "Dynamic resolution", 0, ONOFF],
	"particles": ["graphics", "Particles", 0, ["Preset", "Few", "Medium", "Full"]],
	"detail": ["display", "Surface detail", 0, ["Preset", "Simple", "Full"]],
	"look": ["controls", "Look sensitivity", 2, ["60%", "80%", "100%", "125%", "150%"]],
	"motion_blur": ["display", "Speed blur", 0, ["Preset", "Off", "Subtle", "Strong"]],
	"brightness": ["accessibility", "Brightness", 2, ["80%", "90%", "100%", "112%", "125%"]],
	"renderer": ["display", "Renderer (restart)", 0, ["Forward+", "Compatibility"]],
	"day_length": ["world", "Day cycle length", 1, ["12 min", "24 min", "48 min", "96 min"]],
	# Phones and tablets
	"touch_controls": ["touch", "Touch controls", 0, ["Automatic", "Always", "Off"]],
	"touch_steering": ["touch", "Steering", 0, ["Buttons", "Tilt"]],
	"tilt_range": ["touch", "Tilt sensitivity", 2, ["Gentle", "Soft", "Standard", "Quick", "Direct"]],
	"touch_gas": ["touch", "Accelerator", 0, ["Pedal", "Automatic"]],
	"touch_size": ["touch", "Button size", 2, ["80%", "90%", "100%", "115%", "130%"]],
	"touch_opacity": ["touch", "Button opacity", 2, ["25%", "40%", "60%", "80%", "100%"]],
	"haptics": ["touch", "Vibration", 1, ONOFF],
	"battery": ["touch", "Battery saver", 0, ["Off", "On", "Automatic"]],
	"language": ["accessibility", "Language", 0, ["English", "کوردی (بادینی)"]],
	"flashes": ["accessibility", "Flashing effects", 1, ["Reduced", "Full"]],
	"text_size": ["accessibility", "Text size", 0, ["Normal", "Large", "Largest"]],
	"holding": ["controls", "Hold or tap", 0, ["Hold", "Tap for nitro", "Tap for nitro and gas"]],
	"touch_side": ["touch", "Steering side", 0, ["Left", "Right"]],
	"seat": ["camera", "Seat height", 1, ["Low", "Normal", "High", "Highest"]],
}


static func defaults() -> Dictionary:
	var out := {}
	for key: String in TABLE:
		out[key] = TABLE[key][2]
	return out


static func limit(key: String) -> int:
	var values: Variant = TABLE[key][3]
	return values.size() - 1 if values is Array else int(values)


static func label(key: String) -> String:
	return TABLE[key][1]


static func text(key: String, value: int) -> String:
	var values: Variant = TABLE[key][3]
	return str(values[clampi(value, 0, values.size() - 1)]) if values is Array else "%d%%" % roundi(value * 100.0 / values)


static func on_page(page: String) -> Array[String]:
	var out: Array[String] = []
	for key: String in TABLE:
		if TABLE[key][0] == page:
			out.append(key)
	return out
