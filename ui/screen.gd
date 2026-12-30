extends "res://core/module.gd"
## Screen safety and dynamic resolution. A new window mode or size is undone after
## 15 seconds unless it is confirmed, so nobody gets stuck with an unreadable picture.

const Platform = preload("res://mobile/platform.gd")
const HOLD := 15.0
const KEYS := ["fullscreen", "resolution"]
const LEAST := 0.5

var _kept := {}
var _pending := false
var _left := 0.0
var _top := 1.0
var _scale := 1.0
var _clock := 0.0
var _frames := 0
var _calm := 0
var _active := false
var _rose := false
var _patience := 1


func setup(owner) -> void:
	super(owner)
	_keep()


func _exit_tree() -> void:
	_stop()


func _keep() -> void:
	_pending = false
	for key: String in KEYS: _kept[key] = game.profile.settings[key]


func _revert() -> void:
	_pending = false
	for key: String in KEYS:
		var now: int = game.profile.settings[key]
		if now != _kept[key]: game.change_setting(key, _kept[key] - now)
	_keep()


func frame(dt: float) -> void:
	if not Platform.mobile(): _guard(dt) # a phone has one screen mode
	_adapt(dt)


func _guard(dt: float) -> void:
	var ui = game.interface
	if _pending:
		_left -= dt
		if not ui.dialog_open(): # cancelled, or the page was left
			_revert()
		elif _left <= 0.0:
			ui.close_dialog()
			_revert()
		else:
			ui.dialog_text(_question())
		return
	if KEYS.all(func(key): return game.profile.settings[key] == _kept[key]):
		return
	if game.game_state != "settings": # the fullscreen key undoes itself
		_keep()
		return
	_pending = true
	_left = HOLD
	ui.confirm("Keep this picture?", _question(), "Keep", _keep)


func _question() -> String:
	return "Going back to the previous screen mode in %d seconds." % ceili(_left)


## The next 3D scale. gpu is 0 when the driver cannot measure it.
static func next_scale(scale: float, top: float, frame_ms: float, gpu_ms: float, budget: float, calm: int, least: float = LEAST) -> float:
	if frame_ms > budget * 1.08 and (gpu_ms <= 0.0 or gpu_ms > budget * 0.8):
		return maxf(least, scale - (0.1 if frame_ms > budget * 1.4 else 0.05))
	# Climb slowly, and only with time to spare, or the picture would pump.
	if calm >= 4 and (gpu_ms < budget * 0.7 if gpu_ms > 0.0 else frame_ms < budget * 1.03):
		return minf(top, scale + 0.05)
	return scale


## A phone's scale is a share of a very fine screen already; never go below 480 lines.
func _least() -> float:
	if not Platform.mobile(): return LEAST
	var pixels := Vector2(get_window().size)
	return minf(_top, 480.0 / maxf(minf(pixels.x, pixels.y), 480.0))


func _budget() -> float:
	var limit: int = Engine.max_fps
	return 1000.0 / (limit if limit > 0 else 60)


## The graphics module sets the wanted scale again after every change of settings.
func settings_changed(_settings: Dictionary) -> void:
	_active = false


func _stop() -> void:
	if _active:
		get_viewport().scaling_3d_scale = _top
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), false)
	_active = false


func _adapt(dt: float) -> void:
	if game.profile.settings.dynamic == 0 or game.game_state != "drive":
		_stop()
		return
	var view := get_viewport()
	if not _active:
		_active = true
		_top = view.scaling_3d_scale
		_scale = _top
		_calm = 0
		_clock = 0.0
		_frames = 0
		RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
	_clock += dt
	_frames += 1
	if _clock < 0.5:
		return
	var spent := _clock * 1000.0 / _frames
	_clock = 0.0
	_frames = 0
	var next := next_scale(_scale, _top, spent, RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid()), _budget(), _calm / _patience, _least())
	# Phones cannot say how busy the graphics chip is. If a step up did not hold, wait
	# longer before the next try, so the picture does not pump.
	if Platform.mobile() and next < _scale and _rose: _patience = mini(_patience * 2, 32)
	if next != _scale: _rose = next > _scale
	_calm = 0 if next != _scale else _calm + 1
	if next != _scale:
		_scale = next
		view.scaling_3d_scale = next
