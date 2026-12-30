extends RefCounted
## Registry of every player setting. Values are stored as small integers: an
## index into "values", or a number of "step" units. Append entries freely;
## never change the meaning of an existing index, because saves store it.

const PAGES := ["graphics", "world", "driving", "controls", "audio", "camera", "accessibility"]
const PAGE_TITLES := {"graphics": "Graphics", "world": "World", "driving": "Driving", "controls": "Input",
	"audio": "Audio", "camera": "Camera and HUD", "accessibility": "Accessibility"}
const ONOFF := ["Off", "On"]
const QUALITY := ["Low", "Medium", "High", "Ultra"]

## key: [page, label, default, values, or maximum with a percentage step]
const TABLE := {
	"graphics": ["graphics", "Quality preset", 1, QUALITY],
	"time": ["world", "Time of day", 0, ["Sunset", "Day", "Midnight", "Dawn", "Day cycle", "Morning", "Afternoon", "Golden hour", "Blue hour"]],
	"weather": ["world", "Weather", 0, ["Clear", "Rain", "Fog", "Partly cloudy", "Overcast", "Light rain", "Heavy rain", "Thunderstorm", "Changing"]],
	"traffic": ["world", "Traffic", 2, ["Off", "Light", "Normal", "Busy"]],
	"camera": ["camera", "Camera view", 0, ["Chase", "Cockpit", "Hood", "Bumper"]],
	"steering": ["controls", "Steering response", 2, ["Gentle", "Soft", "Standard", "Quick", "Direct"]],
	"sound": ["audio", "Master volume", 7, 10],
	"shake": ["camera", "Impact shake", 1, ONOFF],
	"fps": ["graphics", "FPS counter", 0, ONOFF],
	"fullscreen": ["graphics", "Fullscreen", 0, ["Windowed", "Fullscreen"]],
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
	"units": ["accessibility", "Speed units", 0, ["km/h", "mph"]],
	"police": ["world", "Police", 2, ["Off", "Relaxed", "Standard", "Strict"]],
	"voice_volume": ["audio", "Radio and navigation", 7, 10],
	"difficulty": ["driving", "Opponents", 1, ["Beginner", "Normal", "Hard", "Expert"]],
	"radio": ["audio", "Car radio", 1, ["Off", "Neon Tide", "Harbor Dub", "Redline Radio", "Late Glass"]],
	"hud_detail": ["camera", "Instruments", 1, ["Essential", "Standard", "Full"]],
	"hints": ["camera", "Driving tips", 1, ONOFF],
	"contrast": ["accessibility", "High contrast", 0, ONOFF],
	"colors": ["accessibility", "Color palette", 0, ["Standard", "Red-green safe", "Blue-yellow safe"]],
	"subtitles": ["accessibility", "Subtitles", 1, ONOFF],
	"reduced_motion": ["accessibility", "Reduced motion", 0, ONOFF],
	"flashes": ["accessibility", "Flashing effects", 1, ONOFF],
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
