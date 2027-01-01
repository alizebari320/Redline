extends RefCounted
## Decides when a phone should stop chasing a frame rate that it cannot hold. A steady
## 30 looks calmer than anything between 35 and 55.
##
## ui/screen.gd answers first, with a smaller picture, and is at its smallest after about
## four seconds. If most pictures still come late after that, the processor or the number
## of objects is the limit, and only a lower rate helps.

const WINDOW := 1.0 # seconds judged at a time
const PATIENCE := 8 # late windows in a row
const LATE := 1.2 # times the planned length of a picture
const HOPELESS := 1.6 # so late that a second of it counts twice
const GIVE_UP := 2 # drives in which the full rate failed before it is not tried again

var steady := false # keeping to the lower rate
var _failed := 0
var _late := 0
var _clock := 0.0
var _pictures := 0
var _worst := 0.0


## A new drive gets another try, a phone that failed twice does not.
func new_drive() -> void:
	if _failed < GIVE_UP: steady = false
	pause()


## The player chose another rate or picture: everything may be different now.
func forget() -> void:
	steady = false
	_failed = 0
	pause()


## What was seen before a pause says nothing about the time after it.
func pause() -> void:
	_late = 0
	_clock = 0.0
	_pictures = 0
	_worst = 0.0


## One picture of a drive, and the rate it was meant to have. Returns true when this
## picture settled it. Loading or a single stall never does.
func watch(dt: float, rate: int) -> bool:
	if steady or rate <= 30: return false
	var planned := 1.0 / mini(rate, 60) # 70 on a faster display is no reason to drop to 30
	dt = minf(dt, planned * 4.0)
	_worst = maxf(_worst, dt)
	_clock += dt
	_pictures += 1
	if _clock < WINDOW: return false
	var usual := (_clock - _worst) / maxi(1, _pictures - 1)
	_late = 0 if usual <= planned * LATE else _late + (2 if usual > planned * HOPELESS else 1)
	_clock = 0.0
	_pictures = 0
	_worst = 0.0
	if _late < PATIENCE: return false
	steady = true
	_failed += 1
	_late = 0
	return true
