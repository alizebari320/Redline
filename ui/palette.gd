extends RefCounted
## Colors of gates, arrows and beacons in the world for the chosen palette.

## Set from the "colors" setting: standard, red-green safe, blue-yellow safe.
static var choice := 0

const SAFE := {
	"ice": [Color("63b3ff"), Color("8ff0a4")],
	"edge": [Color("1f6fd0"), Color("2f9a55")],
	"red": [Color("ff9a3c"), Color("ff4b3e")],
	"gold": [Color("fff0a8"), Color("ffa3d1")],
	"green": [Color("f4f9ff"), Color("8ff0a4")],
}


static func tint(role: String, standard: Color) -> Color:
	return SAFE[role][choice - 1] if choice > 0 and SAFE.has(role) else standard
