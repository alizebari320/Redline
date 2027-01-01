extends "res://core/module.gd"
## Gives the drive overlay its display options and teaches the controls: one short
## tip the first time a situation comes up, remembered per driver.

const Badini = preload("res://core/badini.gd")
const Palette = preload("res://ui/palette.gd")
const Actions = preload("res://core/input_actions.gd")

## id: [text with {action} placeholders, seconds on screen]
const TIPS := {
	"drive": ["{throttle} accelerates and {brake} brakes. Steer with {steer_left} and {steer_right}.", 7.0],
	"drift": ["Hold {handbrake} while turning to slide.", 7.0],
	"nitro": ["Hold {nitro} while accelerating to boost. Nitro is unlimited.", 6.0],
	"map": ["{map} opens the map. Pick a destination and follow the blue line.", 7.0],
	"stuck": ["{reset} puts the car back on the road.", 6.0],
	"police": ["Patrols noticed you. Get out of sight and stay there until the bar fills.", 7.0],
	"dent": ["Press {repair} to repair the car while driving.", 6.0],
	"fuel": ["Fuel is low. Stop beside a station and press {interact}.", 7.0],
	"gears": ["Shift up with {shift_up} and down with {shift_down}.", 7.0],
	"rain": ["Wet roads grip less. Brake earlier than you think.", 6.0],
	"gates": ["Drive through the lit gates. The arrow shows the next turn.", 7.0],
	"radio": ["{radio} changes the radio station.", 5.0],
}
## Tips that do more than name a key while playing by touch.
const TOUCH_TIPS := {
	"drive": "Hold GAS to accelerate and BRAKE to stop. Steer with the arrows on the left.",
	"tilt": "Hold GAS to accelerate and BRAKE to stop. Steer by turning the phone.",
	"stuck": "RESET puts the car back on the road.",
	"nitro": "NITRO is unlimited. Hold it with one finger to accelerate and boost.",
	"dent": "Tap the REPAIR wrench to fix the car while driving.",
	"map": "Tap the minimap to pick a destination. Tap X to close the map.",
}
const GAP := 5.0

var _tip := ""
var _left := 0.0
var _rest := 3.0
var _still := 0.0
var _moving := 0.0


func setup(owner) -> void:
	super(owner)
	settings_changed(game.profile.settings)


func settings_changed(settings: Dictionary) -> void:
	Palette.choice = settings.colors


func _seen() -> Dictionary:
	return game.profile.record("tips")


func reset_drive() -> void:
	_tip = ""
	_rest = 3.0
	_still = 0.0
	_moving = 0.0


## Show a tip once per driver.
func teach(id: String) -> void:
	if not _tip.is_empty() or _rest > 0.0 or _seen().has(id) or game.profile.settings.hints == 0:
		return
	_seen()[id] = true
	_tip = id
	_left = TIPS[id][1]


func drive_step(dt: float) -> void:
	var player = game.player
	_still = _still + dt if player.speed < 4.0 else 0.0
	_moving += dt if player.speed > 40.0 else 0.0
	if not _tip.is_empty():
		_left -= dt
		if _left <= 0.0:
			_tip = ""
			_rest = GAP
		return
	_rest -= dt
	if _rest > 0.0:
		return
	# The most pressing lesson first.
	if not _seen().has("drive"): teach("drive")
	elif game.traffic.heat > 0: teach("police")
	elif player.sim.fuel_on and player.sim.fuel < 0.15: teach("fuel")
	elif player.damage > 0.25 and game.profile.settings.damage > 0: teach("dent")
	elif _still > 9.0 and _moving > 2.0: teach("stuck")
	elif game.activity and game.activity.target.is_finite() and not _seen().has("gates"): teach("gates")
	elif player.sim.gearbox > 0: teach("gears")
	if _tip.is_empty() and _moving > 12.0 and not _seen().has("drift"): teach("drift")
	if _tip.is_empty() and _moving > 30.0 and not _seen().has("nitro"): teach("nitro")
	if _tip.is_empty() and _moving > 45.0 and game.climate.wet > 0.4: teach("rain")
	if _tip.is_empty() and _moving > 55.0 and game.activity == null: teach("map")
	if _tip.is_empty() and _moving > 90.0 and game.module("radio"): teach("radio")


func text(id: String) -> String:
	var line: String = TIPS[id][0]
	if id == "dent" and game.using_pad and game.interface.action_name("repair") == "--":
		return "Assign a button to Repair car in Change controls to fix damage while driving."
	if game.interface.touch: line = TOUCH_TIPS.get("tilt" if id == "drive" and game.profile.settings.touch_steering == 1 else id, line)
	line = Badini.localize(line)
	for name: String in Actions.TABLE:
		if line.contains("{" + name + "}"):
			var key: String = game.interface.action_name(name)
			line = line.replace("{" + name + "}", key.get_slice(" / ", 0).to_upper())
	return line


func hud(state: Dictionary) -> void:
	var settings: Dictionary = game.profile.settings
	state.detail = settings.hud_detail
	state.contrast = settings.contrast == 1
	state.palette = settings.colors
	state.calm = settings.reduced_motion == 1
	state.steady = settings.flashes == 0
	state.redline = game.player.sim.spec.redline
	state.electric = game.player.sim.spec.electric
	if game.player.sim.gearbox == 2:
		state.clutch = Input.get_action_strength("clutch")
	# Key reminders fade once the car is moving.
	state.keys = settings.hints == 1 and (_moving < 20.0 or _still > 4.0) and not game.interface.touch
	var buttons = game.module("touch")
	if buttons and buttons.active(): state.occupied = buttons.occupied()
	if not _tip.is_empty():
		state.tip = text(_tip)
