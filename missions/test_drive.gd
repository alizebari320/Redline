extends "res://missions/mode.gd"
## Ninety seconds in a dealer's car. Everything the drive would normally earn,
## wear out or record is put back, so it cannot be used for anything but trying.

const LIMIT := 90.0
const START := Vector2(3.5, 400)

var _before := {}
var _ending := false


func start(id: String) -> void:
	super(id)
	clock = 0.0
	var room = game.module("showroom")
	if room.demo < 0: room.demo = game.profile.active
	_before = _picture()
	game._prepare_car(room.demo)
	game.player.damage = 0.0
	game.player.nitro = 1.0
	game.player.sim.fuel = 1.0
	game.player.teleport(START, 0.0)
	info = "Test drive"


func step(dt: float, _night: float) -> void:
	clock += dt
	# Cheap every step; the rest waits for a save or the end. The distance stays clear
	# of the next 500 m reward.
	var p = game.profile
	p.credits = _before.credits
	p.max_speed = _before.max_speed
	p.distance = floorf(_before.distance / 500.0) * 500.0 + 1.0
	info = "Test drive    %d s left" % ceili(maxf(0.0, LIMIT - clock))
	if clock >= LIMIT and not _ending:
		_ending = true
		game.module("showroom").end_test.call_deferred()


func recover() -> bool:
	return game._recover_free_drive()


func cancel() -> void:
	if not _before.is_empty():
		put_back()
		_before = {}
	_ending = false
	super()


func _picture() -> Dictionary:
	var p = game.profile
	return {"credits": p.credits, "distance": p.distance, "max_speed": p.max_speed, "xp": p.xp, "reputation": p.reputation,
		"cars": p.cars.duplicate(true), "records": p.records.duplicate(true)}


## Restores in place: other systems keep references to these dictionaries.
func put_back() -> void:
	if _before.is_empty(): return
	var p = game.profile
	p.credits = _before.credits
	p.max_speed = _before.max_speed
	p.xp = _before.xp
	p.reputation = _before.reputation
	p.distance = _before.distance
	for i in p.cars.size():
		for key in ["fuel", "km", "wear"]: p.cars[i][key] = _before.cars[i][key]
	for section in p.records:
		if not p.records[section] is Dictionary: continue
		_revert(p.records[section], _before.records.get(section, {}))


static func _revert(now: Dictionary, was: Dictionary) -> void:
	for key in now.keys():
		if not was.has(key): now.erase(key)
	for key in was:
		if was[key] is Dictionary and now.get(key) is Dictionary: _revert(now[key], was[key])
		elif was[key] is Dictionary or was[key] is Array: now[key] = was[key].duplicate(true)
		else: now[key] = was[key]
