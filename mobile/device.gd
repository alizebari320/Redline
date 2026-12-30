extends "res://core/module.gd"
## Life as a phone app: into the background and back, the back button, the frame rate,
## the battery saver and when the screen may sleep. Does nothing on a desktop.
##
## Android may end a paused app without another word, so everything is on disk before
## the pause notification returns. No awaits and no deferred work in there.

const Platform = preload("res://mobile/platform.gd")
const Budget = preload("res://mobile/budget.gd")
const Blackbox = preload("res://mobile/blackbox.gd")
const Quality = preload("res://rendering/quality.gd")
const FULL := 60
const REDUCED := 30
const LINGER := 1.5 # seconds of the full rate in menus after a touch
const LOW_CHARGE := 20
const CHECK := 30.0 # seconds between looks at the battery

var saving := false # the battery saver is at work
var away := false # in the background
var _silent := false
var _touched := 0.0
var _look := 0.0
var _limit := FULL
var _pictures := 0 # drawn since the drive began, for the crash record


func settings_changed(settings: Dictionary) -> void:
	if not Platform.mobile(): return
	var limit: int = Quality.FRAME_LIMITS[settings.frame_limit]
	_limit = limit if limit > 0 else FULL # a 120 Hz screen would only drain the battery
	_judge(settings)
	_pace()


func state_changed(state: String) -> void:
	if not Platform.mobile(): return
	if DisplayServer.get_name() != "headless":
		DisplayServer.screen_set_keep_on(state in ["drive", "countdown", "replay"])
	if state in ["drive", "countdown"]: _pictures = 0
	_pace()


func frame(dt: float) -> void:
	if not Platform.mobile(): return
	if game.game_state in ["drive", "countdown"] and _pictures < 600:
		_pictures += 1
		if _pictures < 20 or _pictures % 20 == 0: Blackbox.mark("drive: picture %d" % _pictures)
	_touched = maxf(0.0, _touched - dt)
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
		on = charge >= 0 and charge < LOW_CHARGE + (5 if saving else 0)
	var changed := on != saving
	saving = on
	Quality.saver = on
	return changed


## Frames per second for what is on the screen now.
func rate() -> int:
	if saving: return mini(_limit, REDUCED)
	if game.game_state in ["drive", "countdown", "replay", "photo"] or _touched > 0.0: return _limit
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
			_hush(false)
		NOTIFICATION_WM_GO_BACK_REQUEST:
			back()


## Into the background. main.gd has paused the drive already if the focus went first.
func leave() -> void:
	if away or not game.world_ready: return
	away = true
	game.pause_drive()
	game._save()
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
