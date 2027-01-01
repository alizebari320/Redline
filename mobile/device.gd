extends "res://core/module.gd"
## Life as a phone app: into the background and back, the back button, the frame rate,
## the battery saver and when the screen may sleep. Does nothing on a desktop.
##
## Android may end a paused app without another word, so everything is on disk before
## the pause notification returns. No awaits and no deferred work in there.

const Platform = preload("res://mobile/platform.gd")
const Budget = preload("res://mobile/budget.gd")
const Blackbox = preload("res://mobile/blackbox.gd")
const Governor = preload("res://mobile/governor.gd")
const Quality = preload("res://rendering/quality.gd")
const FULL := 60
const REDUCED := 30
const LINGER := 1.5 # seconds of the full rate in menus after a touch
const LOW_CHARGE := 20
const CHECK := 30.0 # seconds between looks at the battery and the heat
const DISPLAY_CHECK := 5.0 # phones can switch refresh rates during a drive

var saving := false # the battery saver is at work
var governor := Governor.new() # falls back to a steady 30 when 60 cannot be held
var away := false # in the background
var _silent := false
var _touched := 0.0
var _look := 0.0
var _display_left := 0.0
var _limit := FULL
var _low := false # the battery
var _hot := false # the phone
var _choices := [] # of the player, that decide what rate is possible
var _pictures := 0 # drawn since the drive began, for the crash record


## A desktop save can ask for 240 FPS on a 60 Hz phone. Do not make dynamic
## resolution chase frames the display cannot show, or change the saved choice.
static func drive_limit(requested: int, hz: float) -> int:
	var display := roundi(hz) if hz >= 1.0 else FULL
	return mini(display, requested if requested > 0 else FULL)


func _read_display() -> void:
	_display_left = DISPLAY_CHECK
	var hz := 0.0 if DisplayServer.get_name() == "headless" else DisplayServer.screen_get_refresh_rate()
	_limit = drive_limit(Quality.FRAME_LIMITS[game.profile.settings.frame_limit], hz)


func settings_changed(settings: Dictionary) -> void:
	if not Platform.mobile(): return
	var choices := [settings.frame_limit, settings.dynamic, settings.graphics, settings.scale]
	if choices != _choices:
		_choices = choices
		governor.forget()
	_read_display()
	# Graphics runs first. A manual switch or a cold start can change the saver here.
	if _judge(settings): game.module("graphics").settings_changed(settings)
	_pace()


func state_changed(state: String) -> void:
	if not Platform.mobile(): return
	if DisplayServer.get_name() != "headless":
		DisplayServer.screen_set_keep_on(state in ["drive", "countdown", "replay"])
	if state in ["drive", "countdown"]: _pictures = 0
	if state == "drive": _read_display()
	if state == "menu": governor.new_drive()
	else: governor.pause()
	_pace()


func frame(dt: float) -> void:
	if not Platform.mobile(): return
	if game.game_state in ["drive", "countdown"] and _pictures < 600:
		_pictures += 1
		if _pictures < 20 or _pictures % 20 == 0: Blackbox.mark("drive: picture %d" % _pictures)
	# Locking the picture's scale means: as I chose it, whatever the rate.
	if game.game_state == "drive" and game.profile.settings.dynamic == 1 and not saving: governor.watch(dt, _limit)
	_touched = maxf(0.0, _touched - dt)
	_display_left -= dt
	if _display_left <= 0.0: _read_display()
	_look -= dt
	if _look <= 0.0:
		_look = CHECK
		if _judge(game.profile.settings):
			game._apply_settings()
	_pace()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag: _touched = LINGER


## Whether the saver should run. Returns true when that has changed.
func _judge(settings: Dictionary) -> bool:
	var on: bool = settings.battery == 1
	if settings.battery == 2:
		var charge := Budget.charge()
		# A few percent apart, so it does not flicker around the limit.
		_low = charge >= 0 and charge < LOW_CHARGE + (5 if _low else 0)
		# A phone that is too hot slows itself down. Helping early keeps the drive even.
		_hot = Budget.heat() >= (Budget.SEVERE - 1 if _hot else Budget.SEVERE)
		on = _low or _hot
	var changed := on != saving
	saving = on
	Quality.saver = on
	return changed


## Frames per second for what is on the screen now.
func rate() -> int:
	if saving: return mini(_limit, REDUCED)
	if game.game_state in ["drive", "countdown", "replay", "photo"]: return mini(_limit, REDUCED) if governor.steady else _limit
	if _touched > 0.0: return _limit
	return mini(_limit, REDUCED)


func _pace() -> void:
	var wanted := rate()
	if Engine.max_fps != wanted: Engine.max_fps = wanted


func _notification(what: int) -> void:
	if game == null or not Platform.mobile(): return
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT: # a call, the notification shade, another window
			_hush(true)
		NOTIFICATION_APPLICATION_FOCUS_IN:
			if not away: _hush(false)
		NOTIFICATION_APPLICATION_PAUSED:
			leave()
		NOTIFICATION_APPLICATION_RESUMED:
			if away:
				Blackbox.resume()
				Blackbox.mark(game.game_state)
			away = false
			_look = 0.0
			_display_left = 0.0
			_hush(false)
		NOTIFICATION_WM_GO_BACK_REQUEST:
			back()


## Into the background. main.gd has paused the drive already if the focus went first.
func leave() -> void:
	if away or not game.world_ready: return
	away = true
	game.pause_drive()
	game._save(true)
	Blackbox.close()
	_hush(true)
	# Nobody answers the server from the background, so say goodbye while we still can.
	var online = game.module("online")
	if online: online.background()


func _hush(on: bool) -> void:
	if on == _silent: return
	_silent = on
	AudioServer.set_bus_mute(0, on or game.profile.settings.sound == 0)
	if on:
		for pad in Input.get_connected_joypads(): Input.stop_joy_vibration(pad)


## Android's back button is Escape. On the title screen, which Escape cannot leave, it
## offers to quit.
func back() -> void:
	if not game.world_ready or game.quitting: return
	var ui = game.interface
	if game.game_state == "menu" and not ui.dialog_open() and not ui.story_open():
		ui.confirm("Leave the game?", "Your progress is saved.", "Quit", game._quit_game)
		return
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.physical_keycode = KEY_ESCAPE
		key.pressed = down
		get_viewport().push_input(key)


func _exit_tree() -> void:
	Blackbox.close()
	Quality.saver = false
