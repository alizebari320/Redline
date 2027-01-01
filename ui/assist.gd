extends "res://core/module.gd"
## Small helps for the hands: one button into the cockpit and back, and nitro or
## accelerator that stay on after a tap instead of being held.

const COCKPIT := 1

var held := {} # actions kept pressed: "nitro", "throttle"

var _outside := 0 # the view to come back to
var _was := {} # which of them were down in the last step, by key, button or finger
var _touch


func setup(owner) -> void:
	super(owner)
	_touch = game.module("touch")


func _exit_tree() -> void:
	_drop_all()


func reset_drive() -> void: _drop_all()


func state_changed(state: String) -> void:
	if state != "drive": _drop_all()


func settings_changed(settings: Dictionary) -> void:
	if settings.camera != COCKPIT: _outside = settings.camera
	if settings.holding == 0: _drop_all()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]: _drop_all()


func hud(state: Dictionary) -> void:
	state.text_size = game.profile.settings.text_size


## "Reduced" keeps a hint of every impact.
func frame(_dt: float) -> void:
	if game.profile.settings.shake == 2: game.camera.shake = minf(game.camera.shake, 0.07)


func action(name: String) -> bool:
	if name != "cockpit": return false
	var now: int = game.profile.settings.camera
	if now != COCKPIT: _outside = now
	game.change_setting("camera", (_outside if now == COCKPIT else COCKPIT) - now)
	game.toast(game.Camera.VIEWS[game.profile.settings.camera] + " camera")
	return true


func drive_step(_dt: float) -> void:
	var mode: int = game.profile.settings.holding
	if mode == 0: return
	for name: String in (["nitro"] if mode == 1 else ["nitro", "throttle"]):
		var down := _pressed(name)
		if down and not _was.get(name, false):
			if held.has(name): _drop(name)
			else: held[name] = true
		_was[name] = down
	# Braking always ends it.
	if Input.get_action_strength("brake") > 0.2: _drop_all()
	for name: String in held: Input.action_press(name)
	_show()


## Down by the driver's own hand, not because of this module.
func _pressed(name: String) -> bool:
	if _touch and _touch.active(): return _touch._down.has("gas" if name == "throttle" else name)
	for event in InputMap.action_get_events(name):
		if event is InputEventKey and Input.is_physical_key_pressed(event.physical_keycode): return true
		if game.device >= 0:
			if event is InputEventJoypadButton and Input.is_joy_button_pressed(game.device, event.button_index): return true
			if event is InputEventJoypadMotion and Input.get_joy_axis(game.device, event.axis) * event.axis_value > 0.5: return true
	return false


func _drop(name: String) -> void:
	if not held.erase(name): return
	if InputMap.has_action(name): Input.action_release(name)


func _drop_all() -> void:
	for name: String in held.keys(): _drop(name)
	_was.clear()
	_show()


func _show() -> void:
	if _touch == null: return
	var now := {}
	if held.has("nitro"): now.nitro = true
	if held.has("throttle"): now.gas = true
	if now != _touch.latched:
		_touch.latched = now
		_touch.view.queue_redraw()
