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
var _limit := 0
var _worst := 0.0
var _probe := 0
var _previous := 1.0
var _patience := 1


func setup(owner) -> void:
	super(owner)
	_keep()
	# Graphics reapplies the preset on a fold or split-screen resize.
	if Platform.mobile(): get_window().size_changed.connect(_stop.bind(false))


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
static func next_scale(scale: float, top: float, frame_ms: float, gpu_ms: float, budget: float, calm: int, least: float = LEAST, step: float = 0.05) -> float:
	if frame_ms > budget * 1.08 and (gpu_ms <= 0.0 or gpu_ms > budget * 0.8):
		return maxf(least, scale - (2.0 * step if frame_ms > budget * 1.4 else step))
	# Climb slowly, and only with time to spare, or the picture would pump.
	if calm >= 4 and (gpu_ms < budget * 0.7 if gpu_ms > 0.0 else frame_ms < budget * 1.03):
		return minf(top, scale + step)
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
	_stop(false)


func _stop(restore := true) -> void:
	if _active:
		if restore: get_viewport().scaling_3d_scale = _top
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), false)
	_active = false


func _reset_samples() -> void:
	_limit = Engine.max_fps
	_clock = 0.0
	_frames = 0
	_worst = 0.0
	_calm = 0
	_probe = 0
	_patience = 1


## Phone drivers often report no GPU time. Require two uninterrupted seconds
## on budget, then try 5% of the chosen picture (the same lines on any panel).
func _phone_scale(spent: float, gpu: float, budget: float) -> float:
	var steady := spent < budget * 1.03 and (gpu <= 0.0 or gpu < budget * 0.7)
	_calm = _calm + 1 if steady else 0
	var next := next_scale(_scale, _top, spent, gpu, budget, _calm / (2 * _patience), _least(), _top * 0.05)
	if next > _scale:
		_previous = _scale
		_probe = 4 # watch the first second after a rise
	elif _probe > 0:
		_probe -= 1
		if next < _scale:
			# Undo just the failed step. Back off a repeat attempt, up to 16 s.
			next = _previous
			_patience = mini(_patience * 2, 8)
			_probe = 0
		elif _probe == 0:
			_patience = 1 # a later slowdown is a new workload
	if next != _scale: _calm = 0
	return next


func _adapt(dt: float) -> void:
	if game.profile.settings.dynamic == 0 or game.game_state != "drive":
		_stop()
		return
	var view := get_viewport()
	var phone := Platform.mobile()
	if not _active:
		_active = true
		_top = view.scaling_3d_scale
		_scale = _top
		_reset_samples()
		RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
	elif phone and _limit != Engine.max_fps:
		_reset_samples() # do not mix samples from two different refresh rates
	var budget := _budget()
	if phone:
		# A single stall (streaming, shader compilation) should neither end
		# the window early nor make an otherwise steady drive look slow.
		dt = minf(dt, 2.0 * budget / 1000.0)
		_worst = maxf(_worst, dt)
	_clock += dt
	_frames += 1
	if _clock < (0.25 if phone else 0.5) or (phone and _frames < 6):
		return
	var spent := (_clock - _worst) * 1000.0 / (_frames - int(phone))
	_clock = 0.0
	_frames = 0
	_worst = 0.0
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid())
	var next: float
	if phone:
		next = _phone_scale(spent, gpu, budget)
	else:
		next = next_scale(_scale, _top, spent, gpu, budget, _calm)
		_calm = 0 if next != _scale else _calm + 1
	if next != _scale:
		_scale = next
		view.scaling_3d_scale = next
